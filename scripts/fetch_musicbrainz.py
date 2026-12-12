#!/usr/bin/env python3
"""Phony: resumable MusicBrainz work browse and conservative pilot audit.
Python 3.9+, stdlib. No changes to normalized or enriched source files.
"""
import argparse
import collections
import json
import re
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PARTS = 'ca8d3642-ce5f-49f8-91f2-125d72524e6a'
PILOT = ('Mozart', 'Elgar', 'Khachaturian')

def save(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + '.tmp')
    tmp.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding='utf-8')
    tmp.replace(path)

def read(path):
    return json.loads(path.read_text(encoding='utf-8'))

def key(s):
    s = unicodedata.normalize('NFKD', (s or '').casefold())
    s = ''.join(c for c in s if not unicodedata.combining(c))
    return ''.join(c for c in s if c.isalnum())

def parts(w, direction):
    return [r for r in w.get('relations', []) if
            (r.get('type-id') == PARTS or r.get('type') == 'parts')
            and r.get('direction') == direction and r.get('work', {}).get('id')]

def movement_rows(w):
    rows = [{'musicbrainz_id': r['work']['id'], 'title': r['work'].get('title'),
             'position': r.get('ordering-key'), 'attributes': r.get('attributes', [])}
            for r in parts(w, 'forward') if 'movement' in r.get('attributes', [])
            and 'part of collection' not in r.get('attributes', [])]
    return sorted(rows, key=lambda x: (not isinstance(x['position'], int), x['position'] if isinstance(x['position'], int) else 0, x['title'] or ''))

class Client:
    def __init__(self, contact, cache):
        self.contact, self.cache, self.last = contact, cache, 0.0
        self.requests = self.hits = 0
    def page(self, artist, offset):
        path = self.cache / artist / f'{offset:07d}.json'
        if path.exists():
            data = read(path)
            if isinstance(data.get('works'), list) and isinstance(data.get('work-count'), int):
                self.hits += 1
                return data
        params = dict(artist=artist, limit=100, offset=offset, fmt='json', inc='aliases+artist-rels+work-rels')
        url = 'https://musicbrainz.org/ws/2/work?' + urllib.parse.urlencode(params)
        for attempt in range(5):
            time.sleep(max(0, 1.15 - (time.monotonic() - self.last)))
            self.last = time.monotonic()
            self.requests += 1
            try:
                req = urllib.request.Request(url, headers={'User-Agent': f'Phony/0.1 ({self.contact})', 'Accept':'application/json'})
                with urllib.request.urlopen(req, timeout=60) as response:
                    data = json.load(response)
                if not isinstance(data.get('works'), list) or not isinstance(data.get('work-count'), int):
                    raise ValueError('Unexpected MusicBrainz response: ' + str(data)[:300])
                save(path, data)
                return data
            except urllib.error.HTTPError as e:
                if e.code not in (429, 500, 502, 503, 504) or attempt == 4:
                    raise
                delay = e.headers.get('Retry-After', '')
                delay = max(2 ** (attempt + 1), int(delay) if delay.isdigit() else 0)
            except (urllib.error.URLError, TimeoutError, ConnectionError) as e:
                if attempt == 4: raise
                delay = 2 ** (attempt + 1)
            print(f'  Temporary API error; retry in {delay}s', flush=True)
            time.sleep(delay)
    def browse(self, artist):
        offset, rows = 0, {}
        while True:
            data = self.page(artist, offset)
            batch, total = data['works'], data['work-count']
            if data.get('work-offset', offset) != offset:
                raise ValueError('Unexpected page offset')
            for w in batch:
                rows[w['id']] = w
            offset += len(batch)
            if offset >= total: break
            if not batch: raise ValueError('Empty page before end of catalogue')
        if len(rows) != total:
            raise ValueError(f'Pagination inconsistent: {len(rows)} unique rows vs {total}; catalogue may have changed')
        return list(rows.values())

def audit(c, local, remote):
    ids = set(c.get('musicbrainz_artist_ids', []))
    index = collections.defaultdict(set)
    by_id = {w['id']:w for w in remote}
    for w in remote:
        # Only candidates explicitly credited as composed by this artist.
        if not any(r.get('type') == 'composer' and r.get('artist', {}).get('id') in ids for r in w.get('relations', [])):
            continue
        for name in [w.get('title')] + [a.get('name') for a in w.get('aliases', [])]:
            if key(name): index[key(name)].add(w['id'])
    output = []
    for w in local:
        found = sorted(index.get(key(w['title']), set()))
        entry = {'openopus_id':w['id'], 'title':w['title'], 'candidate_count':len(found), 'candidates':[]}
        for mid in found:
            m = by_id[mid]
            entry['candidates'].append({'musicbrainz_id':mid, 'title':m.get('title'), 'type':m.get('type'),
                'attributes':m.get('attributes', []), 'is_part':bool(parts(m,'backward')), 'movements':movement_rows(m)})
        entry['status'] = 'unique_exact_candidate' if len(found)==1 else 'ambiguous' if found else 'unmatched'
        output.append(entry)
    stats = {'composer':c['complete_name'], 'openopus_entries':len(local), 'musicbrainz_entries':len(remote),
             'musicbrainz_entries_with_relations':sum(bool(w.get('relations')) for w in remote),
             'musicbrainz_entries_with_movements':sum(bool(movement_rows(w)) for w in remote),
             'unique_exact_candidates_with_movements':sum(x['status']=='unique_exact_candidate' and bool(x['candidates'][0]['movements']) for x in output),
             'status':dict(collections.Counter(x['status'] for x in output))}
    return stats, output

def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--contact', required=True)
    p.add_argument('--root', type=Path, default=ROOT)
    selection=p.add_mutually_exclusive_group(required=True)
    selection.add_argument('--pilot', action='store_true')
    selection.add_argument('--all', action='store_true')
    selection.add_argument('--composer', action='append')
    args=p.parse_args()
    root=args.root.resolve()
    composers=read(root/'data/enriched/composers.json')
    works=read(root/'data/normalized/works.json')
    selected=composers if args.all else [c for c in composers if any(key(n) in {key(c['name']),key(c['complete_name'])} for n in (PILOT if args.pilot else args.composer))]
    if not selected: p.error('No composer matched the requested selection')
    client=Client(args.contact, root/'data/raw/musicbrainz/pages')
    local=collections.defaultdict(list)
    for w in works: local[w['composer_id']].append(w)
    report, failures, matches = [], [], []
    out=root/'data/musicbrainz'/('full' if args.all else 'pilot' if args.pilot else 'custom')
    for i,c in enumerate(selected,1):
        print(f'[{i}/{len(selected)}] {c["complete_name"]}', flush=True)
        try:
            artist_ids=c.get('musicbrainz_artist_ids') or []
            if not artist_ids: raise ValueError('Missing artist MBID')
            remote={}
            for artist in artist_ids:
                if not re.fullmatch(r'[0-9a-fA-F-]{36}',artist): raise ValueError('Invalid artist MBID')
                remote.update((w['id'],w) for w in client.browse(artist))
            stats, rows=audit(c,local[c['id']],list(remote.values()))
            save(out/'catalogues'/f'{c["id"]}.json',list(remote.values()))
            report.append(stats); matches.extend(rows)
            print('  '+json.dumps(stats,ensure_ascii=False),flush=True)
        except Exception as e:
            failures.append({'composer':c['complete_name'],'error':str(e)})
            print(f'  ERROR: {e}',flush=True)
        save(out/'musicbrainz_report.json',{'composers':report,'failures':failures,'http_requests':client.requests,'cache_hits':client.hits})
        save(out/'match_candidates.json',matches)
    print(f'Outputs: {out}\nSuccessful composers: {len(report)}/{len(selected)}; HTTP requests: {client.requests}; cached pages: {client.hits}',flush=True)
    if failures: raise SystemExit(1)

if __name__=='__main__': main()
