#!/usr/bin/env python3
"""Phony catalogue normalization v1. Standard library only, Python 3.9+.
Run from anywhere: python3 scripts/normalize_catalog.py
Optional: --input-dir ... --output-dir ...
Never modifies source JSON. Metadata is inferred from text, not independently verified.
"""
import argparse
import collections
import json
import re
import unicodedata
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

def clean(value):
    return ' '.join((value or '').split())

def fold(value):
    value = unicodedata.normalize('NFKD', value.casefold())
    value = ''.join(c for c in value if not unicodedata.combining(c))
    return re.sub(r'[^\w]+', ' ', value).strip()

# Order resolves overlapping terms (e.g. "sinfonia concertante").
FORMS = [
    ('Sinfonia concertante', r'sinfonia\s+concertante|symphoni[ey]\s+concertante'),
    ('Concerto grosso', r'concert[oi]\s+gross[oi]'),
    ('Concertino', r'concertin[oi]'),
    ('Sonatina', r'sonatin[ae]|sonatines?'),
    ('Concerto', r'concertos?|concerti'),
    ('Symphony', r'symphon(?:y|ies|ie|ien)|sinfon(?:ia|ie)'),
    ('Sonata', r'sonat(?:a|as|e|es|en)'),
    ('Quartet', r'quartets?|quartett[eoi]?|quatuors?'),
    ('Quintet', r'quintets?|quintett[eoi]?|quintettes?'),
    ('Sextet', r'sextets?|sextuors?|sextettes?'),
    ('Septet', r'septets?|septuors?'), ('Octet', r'octets?|octuors?'),
    ('Nonet', r'nonets?'), ('Trio', r'trios?'), ('Duo', r'duos?|duets?'),
    ('Suite', r'suites?'), ('Overture', r'overtures?|ouvertures?'),
    ('Symphonic poem', r'symphonic poems?|tone poems?|poemes? symphoniques?'),
    ('Opera', r'operas?|singspiel'), ('Ballet', r'ballets?'),
    ('Requiem', r'requiems?'), ('Mass', r'mass(?:es)?|missa|messe[n]?'),
    ('Oratorio', r'oratorios?'), ('Cantata', r'cantatas?|kantaten?'),
    ('Motet', r'motets?'), ('Chorale', r'chorales?'), ('Aria', r'arias?|arien'),
    ('Song', r'songs?|lied(?:er)?|chansons?|melodies?'),
    ('Prelude and fugue', r'preludes? and fugues?|prelude et fugue'),
    ('Prelude', r'preludes?|praeludium'), ('Fugue', r'fugues?|fug[ae]'),
    ('Variation', r'variations?|variationen'), ('Etude', r'etudes?|studies'),
    ('Nocturne', r'nocturnes?|notturn[oi]'), ('Waltz', r'waltz(?:es)?|valses?|walzer'),
    ('Mazurka', r'mazurkas?'), ('Polonaise', r'polonaises?'), ('Rondo', r'rondos?'),
    ('Fantasia', r'fantasias?|fantasies?|fantaisies?|fantasy|phantasy'),
    ('Serenade', r'serenades?|serenata'), ('Divertimento', r'divertiment[oi]'),
    ('Toccata', r'toccatas?'), ('Passacaglia', r'passacagli[ae]|passacailles?'),
    ('Chaconne', r'chaconnes?|ciaccona'), ('March', r'march(?:es)?|marchas?'),
    ('Dance', r'dances?|danzas?'), ('Minuet', r'minuets?|menuets?'),
]
FORM_RE = [(name, re.compile(r'\b(?:'+pat+r')\b')) for name,pat in FORMS]
INSTRUMENTS = {
    'Piano': r'pianos?|pianofortes?|fortepianos?', 'Violin': r'violins?|violons?',
    'Cello': r'cellos?|violoncellos?|violoncelles?', 'Viola': r'violas?(?!\s+(?:da|de)\s+gamba)|altos?(?!\s+(?:voice|singer))',
    'Viola da gamba': r'viola (?:da|de) gamba|viols?', 'Double bass': r'double bass(?:es)?|contrabass(?:es)?|contrebasses?',
    'Flute': r'flutes?', 'Piccolo': r'piccolos?', 'Recorder': r'recorders?|flute a bec',
    'Oboe': r'oboes?|hautbois', 'English horn': r'english horns?|cor anglais',
    'Clarinet': r'clarinets?|clarinettes?', 'Bass clarinet': r'bass clarinets?',
    'Bassoon': r'bassoons?|bassons?', 'Contrabassoon': r'contrabassoons?',
    'Horn': r'(?:french )?horns?', 'Trumpet': r'trumpets?|trompettes?', 'Trombone': r'trombones?', 'Tuba': r'tubas?',
    'Harp': r'harps?|harpes?', 'Harpsichord': r'harpsichords?|clavecins?', 'Organ': r'organs?|orgues?',
    'Guitar': r'guitars?|guitares?', 'Lute': r'lutes?|luths?', 'Mandolin': r'mandolins?',
    'Saxophone': r'saxophones?|saxaphones?', 'Accordion': r'accordions?', 'Harmonica': r'harmonicas?',
    'Glass harmonica': r'glass harmonicas?', 'Marimba': r'marimbas?', 'Timpani': r'timpani|kettledrums?',
    'Percussion': r'percussion', 'Celesta': r'celestas?', 'Keyboard': r'keyboards?',
}
# Match longer instrument phrases before shorter ones, non-overlapping.
INST_RE = re.compile('|'.join('(?P<I%d>\\b(?:%s)\\b)'%(i,p) for i,(n,p) in enumerate(sorted(INSTRUMENTS.items(),key=lambda x:-len(x[0])))))
INST_NAMES = [n for n,p in sorted(INSTRUMENTS.items(),key=lambda x:-len(x[0]))]
FR_ALIASES = {'Cello':'violoncelle', 'Violin':'violon', 'Viola':'alto', 'Flute':'flute traversiere', 'Oboe':'hautbois', 'Clarinet':'clarinette', 'Bassoon':'basson', 'Horn':'cor', 'Trumpet':'trompette', 'Harp':'harpe', 'Organ':'orgue', 'Harpsichord':'clavecin', 'Guitar':'guitare', 'Double bass':'contrebasse'}
FORM_ALIASES = {'Symphony':'symphonie', 'Sonata':'sonate', 'Quartet':'quatuor', 'Quintet':'quintette', 'Overture':'ouverture', 'Mass':'messe', 'Song':'lied chanson', 'Waltz':'valse', 'Prelude':'prelude', 'Fugue':'fugue'}

def instruments(text):
    # Avoid interpreting vocal alto as viola and bass horn as French horn.
    text = re.sub(r'\balto\b(?!\s+(?:flute|saxophone))', '', text)
    text = re.sub(r'\b(?:basset|bassett) horns?\b','',text)
    return list(dict.fromkeys(INST_NAMES[int(m.lastgroup[1:])] for m in INST_RE.finditer(text)))

def classify(title, subtitle):
    for field in (title, subtitle):
        matches = [(m.start(), i, label) for i,(label,rx) in enumerate(FORM_RE) if (m:=rx.search(field))]
        if matches:
            return min(matches)[2]
    return None

def solo_instruments(title, subtitle, form):
    if form not in {'Concerto','Concertino','Concerto grosso','Sinfonia concertante'}:
        return []
    # Only use explicit solo mentions, simple instrument + concerto names, or
    # a named concerto with a clearly separated orchestral accompaniment.
    for text in (title, subtitle):
        explicit = re.findall(r'\bsolo\s+(?:\d+\s+)?([a-z]+(?:\s+[a-z]+)?)', text)
        if explicit:
            result = instruments(' '.join(explicit))
            if result: return result
    m = re.search(r'\bconcert(?:os?|i|in[oi])\b', title)
    if m and form in {'Concerto','Concertino'}:
        before = title[:m.start()].strip()
        found = list(INST_RE.finditer(before))
        if found and found[-1].end() == len(before):
            return instruments(before)
    if re.search(r'\b(?:a cinque|a [45678]|continuo)\b', title+' '+subtitle):
        return []
    for text in (title, subtitle):
        m = re.search(r'\bfor\s+(.+?)\s+(?:and|with)\s+(?:(?:string|chamber|small|full|symphony)\s+)?(?:orchestra|strings|wind instruments|wind ensemble)\b', text)
        if m:
            return instruments(m.group(1))
        # "Concerto for two pianos in E flat major" -- no listed ensemble.
        if form in {'Concerto','Concertino'}:
            m = re.search(r'\bconcert(?:os?|i|in[oi])\s+for\s+(.+?)(?:\s+in\s+[a-g]\b|\s+op\b|\s+no\b|$)', text)
            if m and not re.search(r'\b(?:strings|orchestra|continuo|ensemble|winds|brass|band)\b',m.group(1)):
                return instruments(m.group(1))
    return []

KEY_RE = re.compile(r'\bin\s+([A-Ga-g])\s*(flat|sharp|[- ]?flat|[- ]?sharp|♭|♯|b|#)?\s+(major|minor)\b', re.I)
# Catalogue prefixes with strong textual signals; short ambiguous prefixes are
# restricted to specific composers. Keep multiple refs and subnumbers.
CATALOGUES = [
 ('Op.',r'op(?:us)?',None), ('WoO',r'woo',None), ('BWV',r'bwv',None),
 ('RV',r'rv',None), ('HWV',r'hwv',None), ('TWV',r'twv',None), ('Hob.',r'hob',None),
 ('Wq.',r'wq',None), ('SWV',r'swv',None), ('S.','s',('Liszt',)),
 ('K.',r'k(?:v)?',('Mozart','Scarlatti')), ('D.',r'd',('Schubert',)),
 ('B.',r'b',('Dvořák','Chopin','Albéniz')), ('L.',r'l',('Debussy','Scarlatti')),
 ('G.',r'g',('Boccherini',)), ('H.',r'h',('Bach','Martinů','Honegger','Holst','Britten')),
 ('FP',r'fp',('Poulenc',)), ('Z.',r'z',('Purcell',)), ('M.',r'm',('Ravel','Franck')),
 ('Sz.',r'sz',('Bartók',)), ('BB',r'bb',('Bartók',)), ('W.',r'w',('Antheil',)),
 ('Anh.',r'anh',None), ('R.',r'r',('Rachmaninoff','Rachmaninov')),
]
REF_VALUE = r'(?:anh\.?\s*)?(?:[ivxlcdm]+[a-z]?\s*[:.]\s*)?(?:[a-z]\s*[:.]?\s*)?\d+[a-z]?(?:\s*[:/\-]\s*[a-z]?\d+[a-z]?)*(?:\s*,?\s*no\.?\s*\d+[a-z]?)?'

def references(title, composer):
    result=[]
    for label,pat,allowed in CATALOGUES:
        if allowed and composer not in allowed: continue
        for m in re.finditer(r'(?<!\w)(?:'+pat+r')\.?\s*('+REF_VALUE+r')(?!\w)',title,re.I):
            # one-letter catalogue prefixes should have a punctuation separator
            # to avoid interpreting a musical pitch as a reference.
            if len(pat)==1 and not re.match(r'^'+pat+r'\.',m.group(0),re.I): continue
            item={'system':label,'number':clean(m.group(1)),'raw':m.group(0)}
            result.append((m.start(), item))
    return [v for _,v in sorted(result,key=lambda x:x[0])]

def normalize_work(w,c):
    title=clean(w['title']); subtitle=clean(w.get('subtitle')); search=clean(w.get('searchterms'))
    t,s=fold(title),fold(subtitle)
    # Don't derive instrumentation from descriptive references to other works.
    desc = re.split(r'\b(?:based on|arrangement of|after|transcription of)\b',s)[0]
    form=classify(t,desc)
    ins=instruments(t+' '+desc)
    # A solo label is a separate, deliberately more restrictive field.
    solo=solo_instruments(t,desc,form)
    key=KEY_RE.search(title)
    if key:
        accidental=(key.group(2) or '').lower().strip(' -')
        accidental={'b':'flat','♭':'flat','#':'sharp','♯':'sharp'}.get(accidental,accidental)
        key_value=' '.join(x for x in [key.group(1).upper(),accidental,key.group(3).lower()] if x)
    else: key_value=None
    refs=references(title,c['name'])
    # A number after "no." can be an opus subnumber, not necessarily a work number.
    num=re.search(r'\b(?:concerto|symphony|sonata|quartet|quintet|trio|suite|concertino)\s+no\.?\s*(\d+[a-z]?)\b',title,re.I)
    aliases=[FR_ALIASES[i] for i in ins if i in FR_ALIASES]+[FORM_ALIASES.get(form,'')]
    ref_search=[r['system']+' '+r['number'] for r in refs]+[re.sub(r'\W','',r['system']+r['number']) for r in refs]
    return {**w,'title':title,'source_title':w['title'],'subtitle':subtitle,'searchterms':search,
            'popular':w.get('popular') in ('1',1,True),'recommended':w.get('recommended') in ('1',1,True),
            'composer_name':c['complete_name'],'epoch':c['epoch'],'form':form,'instruments':ins,'solo_instruments':solo,
            'key':key_value,'work_number':num.group(1) if num else None,'catalogue_references':refs,
            'composition_year':None,'duration_minutes':None,
            'search_text':fold(' '.join([c['complete_name'],c['name'],title,subtitle,search,form or '',key_value or '',*ins,*aliases,*ref_search])),
            'metadata_method':'text_rules_v1'}

def dump(path,obj):
    temp=path.with_suffix('.tmp'); temp.write_text(json.dumps(obj,ensure_ascii=False,indent=2)+'\n',encoding='utf-8'); temp.replace(path)

def main():
    p=argparse.ArgumentParser(description=__doc__); p.add_argument('--input-dir',type=Path,default=ROOT/'data/processed'); p.add_argument('--output-dir',type=Path,default=ROOT/'data/normalized'); a=p.parse_args()
    if a.input_dir.resolve()==a.output_dir.resolve(): p.error('Input and output directories must differ.')
    composers=json.loads((a.input_dir/'composers.json').read_text(encoding='utf-8'))
    works=json.loads((a.input_dir/'works.json').read_text(encoding='utf-8'))
    by_id={c['id']:c for c in composers}
    if len(by_id)!=len(composers) or len({w['id'] for w in works})!=len(works): raise ValueError('Duplicate source IDs')
    if any(w['composer_id'] not in by_id or not clean(w['title']) for w in works): raise ValueError('Invalid work title or composer link')
    counts=collections.Counter(w['composer_id'] for w in works)
    cs=[{**c,'birth_year':int(c['birth'][:4]) if c.get('birth') else None,'death_year':int(c['death'][:4]) if c.get('death') else None,'catalogue_count':counts[c['id']]} for c in composers]
    ws=[normalize_work(w,by_id[w['composer_id']]) for w in works]
    groups=collections.defaultdict(list)
    for w in ws: groups[(w['composer_id'],fold(w['title']))].append(w)
    duplicate_groups=[]
    for (cid,title),group in groups.items():
        if len(group)>1:
            ids=sorted(w['id'] for w in group)
            duplicate_groups.append({'composer_id':cid,'title':group[0]['title'],'work_ids':ids,'genres':sorted({w['genre'] for w in group}),'status':'review_required'})
            for w in group: w['potential_duplicate_ids']=[i for i in ids if i!=w['id']]
    for w in ws: w.setdefault('potential_duplicate_ids',[])
    forms=collections.Counter(w['form'] or 'Unclassified' for w in ws)
    inst=collections.Counter(i for w in ws for i in w['instruments'])
    solos=collections.Counter(i for w in ws for i in w['solo_instruments'])
    coverage={field:sum(bool(w[field]) for w in ws) for field in ['form','instruments','solo_instruments','key','work_number','catalogue_references']}
    report={'version':'text_rules_v1','composers':len(cs),'works':len(ws),'unique_work_ids':len({w['id'] for w in ws}),'coverage_counts':coverage,'coverage_percent':{k:round(100*v/len(ws),2) if ws else 0 for k,v in coverage.items()},'forms':dict(forms.most_common()),'instruments':dict(inst.most_common()),'solo_instruments':dict(solos.most_common()),'potential_duplicate_groups':len(duplicate_groups),'potential_duplicate_entries':sum(len(g['work_ids']) for g in duplicate_groups),'removed_entries':0,'notes':['All extracted classifications are heuristic, not verified musical metadata.','Missing information is not guessed.','Duplicate candidates remain distinct until reviewed.','Instrument mentions do not represent complete instrumentation.']}
    a.output_dir.mkdir(parents=True,exist_ok=True)
    for name,obj in [('composers.json',cs),('works.json',ws),('normalization_report.json',report),('duplicate_candidates.json',duplicate_groups)]: dump(a.output_dir/name,obj)
    print(f'Complete: {len(cs)} composers, {len(ws)} works; no entries removed.')
    for k,v in coverage.items(): print(f'{k:23} {v:6} / {len(ws)} ({report["coverage_percent"][k]}%)')
    print(f'Duplicate candidate groups: {len(duplicate_groups)}')
    print(f'Outputs: {a.output_dir}')

if __name__=='__main__': main()
