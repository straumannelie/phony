#!/usr/bin/env python3
"""Phony: conservative, cached Wikidata / Wikipedia composer enrichment.
Python 3.9+, standard library only. Does not alter normalized inputs.
"""
import argparse, hashlib, json, os, re, time, unicodedata
from pathlib import Path
from urllib.parse import urlencode, quote
from urllib.request import Request, urlopen
from urllib.error import HTTPError, URLError
from collections import Counter

ROOT = Path(__file__).resolve().parent.parent
WD = 'https://www.wikidata.org/w/api.php'
WP = 'https://en.wikipedia.org/w/api.php'

def fold(s):
    s = unicodedata.normalize('NFKD', s.casefold())
    return ' '.join(re.sub(r'[^\w]+', ' ', ''.join(c for c in s if not unicodedata.combining(c))).split())

def write(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + '.tmp')
    tmp.write_text(json.dumps(data, ensure_ascii=False, indent=2)+'\n', encoding='utf-8')
    tmp.replace(path)

class Client:
    def __init__(self, cache, contact, delay):
        self.cache, self.delay = cache, max(delay, 1.0)
        self.ua = 'PhonyComposerCatalog/0.1 (personal classical music catalog; '+contact+') Python-urllib'
        self.last = 0
    def get(self, endpoint, **params):
        params = dict(params, format='json', maxlag=5)
        url = endpoint+'?'+urlencode(sorted(params.items()))
        path = self.cache/(hashlib.sha256(url.encode()).hexdigest()+'.json')
        if path.exists():
            return json.loads(path.read_text(encoding='utf-8'))
        for attempt in range(5):
            time.sleep(max(0, self.delay-(time.monotonic()-self.last)))
            self.last = time.monotonic()
            retry = 0
            try:
                with urlopen(Request(url, headers={'User-Agent':self.ua,'Accept':'application/json'}), timeout=40) as r:
                    obj = json.load(r)
                if 'error' not in obj:
                    write(path,obj); return obj
                if obj['error'].get('code') not in ('maxlag','ratelimited','readonly'):
                    raise RuntimeError(str(obj['error']))
            except HTTPError as e:
                if e.code not in (429, 500, 502, 503, 504): raise
                try: retry = float(e.headers.get('Retry-After', '0'))
                except ValueError: pass
            except (URLError, TimeoutError, json.JSONDecodeError):
                pass
            time.sleep(max(retry, 2**(attempt+1)))
        raise RuntimeError('API unavailable after retries: '+endpoint)
    def entities(self, ids, props='labels|aliases|descriptions|claims|sitelinks'):
        out = {}
        ids = sorted(set(ids))
        for i in range(0,len(ids),40):
            params = {'action':'wbgetentities','ids':'|'.join(ids[i:i+40]),'props':props,'languages':'en'}
            if 'sitelinks' in props: params['sitefilter']='enwiki'
            out.update(self.get(WD, **params)['entities'])
        return out

def values(e,p):
    claims = [c for c in e.get('claims',{}).get(p,[]) if c.get('rank')!='deprecated' and 'datavalue' in c.get('mainsnak',{})]
    preferred = [c for c in claims if c.get('rank')=='preferred']
    return [c['mainsnak']['datavalue']['value'] for c in preferred or claims]

def ids(e,p):
    return list(dict.fromkeys(v['id'] for v in values(e,p) if isinstance(v,dict) and 'id' in v))

def dates(e,p):
    out=[]
    for v in values(e,p):
        if not isinstance(v,dict): continue
        m=re.match(r'^\+(\d+)-(\d\d)-(\d\d)T',v.get('time',''))
        if not m or v.get('precision',0)<9: continue
        y,mo,d=map(int,m.groups()); precision=v['precision']
        # Do not silently convert Julian calendar dates to Gregorian.
        out.append({'year':y,'month':mo if precision>=10 and mo else None,'day':d if precision>=11 and d else None,'precision':precision,'calendar':v.get('calendarmodel')})
    return out

def names(e):
    return {fold(x['value']) for x in list(e.get('labels',{}).values()) + [a for group in e.get('aliases',{}).values() for a in group] if x.get('value')}

def match(c,e):
    if 'Q5' not in ids(e,'P31'): return False
    if fold(c['complete_name']) not in names(e): return False
    if c.get('birth_year') not in {d['year'] for d in dates(e,'P569')}: return False
    death={d['year'] for d in dates(e,'P570')}
    if c.get('death_year') and death and c['death_year'] not in death: return False
    desc=e.get('descriptions',{}).get('en',{}).get('value','')
    return 'Q36834' in ids(e,'P106') or bool(re.search(r'\bcomposer\b',desc,re.I))

def choose(c, entities):
    hits=[e for e in entities.values() if match(c,e)]
    return hits[0] if len(hits)==1 else None

def enrich(c,e,client):
    q=e['id']; mapping={'citizenships':'P27','occupations':'P106','instruments':'P1303','birth_places':'P19','death_places':'P20'}
    linked={k:ids(e,p) for k,p in mapping.items()}
    label_ids={i for group in linked.values() for i in group}
    entities=client.entities(label_ids,'labels') if label_ids else {}
    result=dict(c,wikidata_id=q,wikidata_url='https://www.wikidata.org/wiki/'+q,
                wikidata_description=e.get('descriptions',{}).get('en',{}).get('value'),
                birth_dates=dates(e,'P569'),death_dates=dates(e,'P570'),
                musicbrainz_artist_ids=values(e,'P434'),wikipedia=None,biography=None,
                enrichment_status='matched')
    for k,group in linked.items():
        result[k]=[{'wikidata_id':i,'label':entities.get(i,{}).get('labels',{}).get('en',{}).get('value')} for i in group]
    title=e.get('sitelinks',{}).get('enwiki',{}).get('title')
    if title:
        obj=client.get(WP,action='query',prop='extracts|info|pageprops',titles=title,redirects=1,exintro=1,explaintext=1,exsentences=3,inprop='url',formatversion=2)
        pages=obj.get('query',{}).get('pages',[])
        if len(pages)==1 and pages[0].get('pageprops',{}).get('wikibase_item')==q:
            page=pages[0]; revision=page.get('lastrevid'); extract=page.get('extract','').strip()
            result['wikipedia']={'title':page['title'],'url':page.get('fullurl') or 'https://en.wikipedia.org/wiki/'+quote(page['title'].replace(' ','_')),'revision_url':f'https://en.wikipedia.org/w/index.php?oldid={revision}' if revision else None,'attribution':'Wikipedia contributors','license':'CC BY-SA 4.0','license_url':'https://creativecommons.org/licenses/by-sa/4.0/','extract_modified':False}
            result['biography']=extract or None
    events=[]
    for typ,prop,place in [('birth','birth_dates','birth_places'),('death','death_dates','death_places')]:
        ds=result[prop]
        if len(ds)==1:
            events.append({'type':typ,'date':ds[0],'places':result[place],'source':result['wikidata_url']})
    return result,events

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--contact',default=os.getenv('PHONY_CONTACT'),help='Your contact email or public project URL for Wikimedia User-Agent')
    p.add_argument('--input-dir',type=Path,default=ROOT/'data/normalized')
    p.add_argument('--output-dir',type=Path,default=ROOT/'data/enriched')
    p.add_argument('--cache-dir',type=Path,default=ROOT/'data/raw/wikimedia_cache')
    p.add_argument('--delay',type=float,default=1.2)
    p.add_argument('--limit',type=int)
    p.add_argument('--composer',help='Filter by exact short or complete name (case/accent insensitive)')
    a=p.parse_args()
    if not a.contact or not ('@' in a.contact or a.contact.startswith('https://')): p.error('Provide --contact with your email or public project URL (Wikimedia API User-Agent).')
    composers=json.loads((a.input_dir/'composers.json').read_text(encoding='utf-8'))
    if a.composer: composers=[c for c in composers if fold(a.composer) in (fold(c['name']),fold(c['complete_name']))]
    if a.limit is not None: composers=composers[:max(0,a.limit)]
    if not composers: p.error('No composers selected')
    # Keep trial output separate from complete output.
    output=a.output_dir/ 'trial' if a.composer or a.limit is not None else a.output_dir
    client=Client(a.cache_dir,a.contact,a.delay)
    enriched=[]; events=[]; review=[]
    for n,c in enumerate(composers,1):
        try:
            search=client.get(WD,action='wbsearchentities',search=c['complete_name'],language='en',uselang='en',type='item',limit=10).get('search',[])
            entities=client.entities([s['id'] for s in search])
            e=choose(c,entities)
            if e is None:
                review.append({'composer_id':c['id'],'name':c['complete_name'],'reason':'no unique strict match','candidates':[{'id':s['id'],'label':s.get('label'),'description':s.get('description')} for s in search]})
                result=dict(c,enrichment_status='review_required'); ev=[]
            else:
                result,ev=enrich(c,e,client)
        except Exception as exc:
            result=dict(c,enrichment_status='error'); ev=[]
            review.append({'composer_id':c['id'],'name':c['complete_name'],'reason':str(exc)})
            if isinstance(exc,HTTPError) and exc.code in (403,429):
                print(f'API access stopped: {exc}. Check User-Agent or rate limits before retrying.',flush=True)
                # Preserve progress and mark rest as unprocessed.
                enriched.append(result)
                enriched.extend(dict(other,enrichment_status='not_processed') for other in composers[n:])
                break
        enriched.append(result)
        events.extend(dict(x,composer_id=c['id']) for x in ev)
        print(f'[{n}/{len(composers)}] {c["complete_name"]}: {result["enrichment_status"]}',flush=True)
        # Stop on repeated service errors rather than hammering the API.
        if len(enriched)>=3 and all(x['enrichment_status']=='error' for x in enriched[-3:]):
            enriched.extend(dict(other,enrichment_status='not_processed') for other in composers[n:]); break
    report={'total':len(composers),'status':dict(Counter(c['enrichment_status'] for c in enriched)), 'biographies':sum(bool(c.get('biography')) for c in enriched),'musicbrainz_ids':sum(bool(c.get('musicbrainz_artist_ids')) for c in enriched),'citizenships':sum(bool(c.get('citizenships')) for c in enriched),'instruments':sum(bool(c.get('instruments')) for c in enriched),'events':len(events),'review_entries':len(review)}
    for name,obj in [('composers.json',enriched),('composer_events.json',events),('composer_review.json',review),('composer_enrichment_report.json',report)]: write(output/name,obj)
    print(json.dumps(report,indent=2)); print('Outputs:',output)

if __name__=='__main__': main()
