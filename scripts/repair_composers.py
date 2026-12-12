#!/usr/bin/env python3
"""Phony: targeted repair of the 30 reviewed composer identities.
Requires enrich_composers.py in the same scripts directory. Standard library only.
"""
import argparse
import collections
import datetime
import json
import os
import shutil
from pathlib import Path
import enrich_composers as ec

# Open Opus id -> reviewed Wikidata QID; sourced from composer_review.json
# and official Wikidata pages for the ten temporary search failures.
OVERRIDES = {
    '108':'Q137739', '159':'Q721439', '42':'Q382748', '201':'Q959136',
    '122':'Q296828', '164':'Q1356404', '62':'Q154770', '130':'Q439572',
    '144':'Q450620', '47':'Q153455', '9':'Q55524', '187':'Q336137',
    '65':'Q183087', '206':'Q78522', '208':'Q7349', '38':'Q77177',
    '179':'Q25872', '85':'Q316795', '18':'Q185647', '82':'Q207717',
    '219':'Q206275', '142':'Q156472', '86':'Q208375', '50':'Q143100',
    '14':'Q192958', '28':'Q311629', '117':'Q143059', '205':'Q215128',
    '21':'Q185040', '181':'Q132682',
}
FILES = ('composers.json','composer_events.json','composer_review.json','composer_enrichment_report.json')

def read(path):
    return json.loads(path.read_text(encoding='utf-8'))

def validate_entity(c,e,q):
    if e.get('id') != q or 'Q5' not in ec.ids(e,'P31'):
        raise ValueError(f'{q} is not the expected human entity')
    desc=e.get('descriptions',{}).get('en',{}).get('value','').lower()
    if 'composer' not in desc and not set(ec.ids(e,'P106')) & {'Q36834','Q21680663'}:
        raise ValueError(f'{q}: composer occupation could not be verified')
    if not e.get('sitelinks',{}).get('enwiki',{}).get('title'):
        raise ValueError(f'{q}: no English Wikipedia article; review required')
    # Identity was reviewed explicitly; differing dates are not overwritten.
    notes=[]
    for key,prop in [('birth_year','P569'),('death_year','P570')]:
        years=sorted({d['year'] for d in ec.dates(e,prop)})
        if c.get(key) is not None and years and c[key] not in years:
            notes.append({'field':key,'openopus':c[key],'wikidata':years})
    return notes

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--contact',default=os.getenv('PHONY_CONTACT'))
    p.add_argument('--output-dir',type=Path,default=ec.ROOT/'data/enriched')
    p.add_argument('--cache-dir',type=Path,default=ec.ROOT/'data/raw/wikimedia_cache')
    p.add_argument('--delay',type=float,default=1.2)
    p.add_argument('--dry-run',action='store_true')
    a=p.parse_args()
    root=a.output_dir
    rows=read(root/'composers.json')
    old_review=read(root/'composer_review.json')
    events=read(root/'composer_events.json')
    if len(rows)!=220 or len({str(c['id']) for c in rows})!=220:
        p.error('Expected 220 unique composers in the full enriched catalogue, not the trial')
    pending=[c for c in rows if c.get('enrichment_status')!='matched']
    review={str(x['composer_id']):x for x in old_review}
    if a.dry_run:
        for c in pending: print(c['id'],c['complete_name'],OVERRIDES.get(str(c['id']),'NO OVERRIDE'))
        print(f'{len(rows)-len(pending)} existing matches preserved; {len(pending)} pending')
        return
    if not pending:
        print('No unresolved composers. Nothing changed.'); return
    if not a.contact or not ('@' in a.contact or a.contact.startswith('https://')):
        p.error('Provide --contact email or public project URL')
    stamp=datetime.datetime.now().strftime('%Y%m%d-%H%M%S-%f')
    backup=root/'backups'/stamp; backup.mkdir(parents=True)
    for name in FILES+('composer_repair_report.json',):
        if (root/name).exists(): shutil.copy2(root/name,backup/name)
    client=ec.Client(a.cache_dir,a.contact,a.delay)
    claimed={c['wikidata_id']:str(c['id']) for c in rows if c.get('wikidata_id')}
    previous_repaired=[]
    if (root/'composer_repair_report.json').exists():
        previous_repaired=read(root/'composer_repair_report.json').get('repaired',[])
    repaired={str(x['composer_id']):x for x in previous_repaired}
    indices={str(c['id']):i for i,c in enumerate(rows)}
    before=len(rows)-len(pending)
    # Fetch all reviewed identities in a single request (up to 40 per batch).
    try:
        entities=client.entities([OVERRIDES[str(c['id'])] for c in pending if str(c['id']) in OVERRIDES])
    except Exception as exc:
        print('Could not fetch reviewed identities; original files unchanged:',exc)
        raise SystemExit(1)
    def save():
        report={'total':len(rows),'status':dict(collections.Counter(c.get('enrichment_status') for c in rows)),
                'biographies':sum(bool(c.get('biography')) for c in rows),
                'musicbrainz_ids':sum(bool(c.get('musicbrainz_artist_ids')) for c in rows),
                'citizenships':sum(bool(c.get('citizenships')) for c in rows),
                'instruments':sum(bool(c.get('instruments')) for c in rows),
                'events':len(events),'review_entries':len(review)}
        for name,obj in [('composers.json',rows),('composer_events.json',events),('composer_review.json',list(review.values())),('composer_enrichment_report.json',report),('composer_repair_report.json',{'repaired':list(repaired.values()),'matched_before_this_run':before,'backup':str(backup)})]:
            ec.write(root/name,obj)
        return report
    consecutive_errors=0
    try:
        for n,c in enumerate(pending,1):
            cid=str(c['id']); q=OVERRIDES.get(cid)
            if not q:
                print(f'[{n}/{len(pending)}] {c["complete_name"]}: no reviewed identity; skipped'); continue
            try:
                e=entities.get(q,{})
                notes=validate_entity(c,e,q)
                if q in claimed and claimed[q]!=cid: raise ValueError('Wikidata identity already assigned to another composer')
                result,ev=ec.enrich(c,e,client)
                result['identity_match_method']='reviewed_wikidata_id'
                result['identity_date_discrepancies']=notes
                if not result.get('biography') or not result.get('musicbrainz_artist_ids'):
                    raise ValueError('Missing biography or MusicBrainz ID; left for review')
                rows[indices[cid]]=result
                claimed[q]=cid
                events[:]=[x for x in events if str(x['composer_id'])!=cid]
                events.extend(dict(x,composer_id=c['id']) for x in ev)
                review.pop(cid,None)
                repaired[cid]={'composer_id':cid,'name':c['complete_name'],'wikidata_id':q,'date_discrepancies':notes}
                consecutive_errors=0
                print(f'[{n}/{len(pending)}] {c["complete_name"]}: matched'+(' (date discrepancy retained)' if notes else ''),flush=True)
            except Exception as exc:
                review[cid]=dict(review.get(cid,{}),composer_id=cid,name=c['complete_name'],repair_error=str(exc),reviewed_wikidata_id=q)
                consecutive_errors+=1
                print(f'[{n}/{len(pending)}] {c["complete_name"]}: unresolved: {exc}',flush=True)
                if consecutive_errors>=3 or getattr(exc,'code',None) in (403,429):
                    print('Stopping after API or validation errors; rerun to resume.'); break
            save()
    except KeyboardInterrupt:
        print('\nInterrupted; preserving completed repairs.')
    report=save()
    print(json.dumps(report,indent=2)); print('Backup:',backup); print('Outputs:',root)

if __name__=='__main__': main()
