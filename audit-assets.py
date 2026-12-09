from pathlib import Path
import collections, csv, json, re, subprocess
root=Path('inspect/LF2 All-In-Ultimate/LF2-All-In-Ultimate')
archive='/recalbox/share/LF2 All-In-Ultimate.rar'
tool=Path('tools/usr/bin/unrar-nonfree').resolve()
prefix='LF2 All-In-Ultimate/LF2-All-In-Ultimate/'
inventory=Path('archive-inventory.log').read_text()
files={p[len(prefix):].lower():p for p in re.findall(r'Name: (.*?)\n        Type: File',inventory) if p.startswith(prefix)}
disk={p.relative_to(root).as_posix().lower():p for p in root.rglob('*') if p.is_file()}
key=b'SiuHungIsAGoodBearBecauseHeIsVeryGood'
translation=[bytes((x-k)%256 for x in range(256)) for k in key]

def decode(data):
    if not data.startswith(b'This data file') and data.lstrip().startswith(b'<'):
        return data.decode('latin1')
    out=bytearray(data[123:])
    for i in range(len(key)):
        out[i::len(key)]=out[i::len(key)].translate(translation[(i+123)%len(key)])
    return out.decode('latin1')

def asset(path):
    if path in disk:
        return disk[path].read_bytes()
    if path in files:
        return subprocess.check_output([tool,'p','-inul',archive,files[path]])
    return None

def normalize(s): return s.replace('\\','/').lower()

catalog=(root/'data/data.txt').read_text()
rows=re.findall(r'id:\s*(\d+)\s+type:\s*(\d+)\s+file:\s*(\S+)',catalog)
ids={int(i) for i,_,_ in rows}
backgrounds=re.findall(r'id:\s*(\d+)\s+file:\s*(\S+)',catalog)
reports=[]
missing=[]
transforms=collections.Counter()
properties=collections.Counter()
bad_paths=[]
stage_lines=[]
for id, kind, path in rows+[(i,'BG',p) for i,p in backgrounds]:
    canonical=normalize(path)
    data=asset(canonical)
    if data is None:
        missing.append((id,canonical,'definition'))
        continue
    decoded=decode(data) if canonical.endswith('.dat') else data.decode('latin1')
    header=re.search(r'<bmp_begin>(.*?)<bmp_end>',decoded,re.S)
    refs=set(re.findall(r'([^\s:<>]+\.(?:bmp|png|wav|mp3|wma|ogg))(?=\s|$)',decoded,re.I))
    absent=sorted(r for r in refs if normalize(r) not in files)
    missing.extend((id,r,'asset') for r in absent)
    properties.update(set(re.findall(r'\b([a-zA-Z_][a-zA-Z_0-9]*):',decoded)))
    states=set(map(int,re.findall(r'\bstate:\s*(-?\d+)',decoded)))
    transforms.update(x for x in states if x>=1000)
    frame_ids=[int(x) for x in re.findall(r'<frame>\s+(\d+)',decoded)]
    oids=set(map(int,re.findall(r'\boid:\s*(\d+)',decoded)))
    if kind=='0':
        h=header[1] if header else ''
        name=re.search(r'name:\s*(\S+)',h)
        portrait=re.search(r'head:\s*(\S+)',h)
        rank=re.search(r'\b(?:power|rank|star):\s*(\S+)',h)
        reports.append((id,name[1] if name else '',canonical,portrait[1] if portrait else '',rank[1] if rank else '',
                        len(frame_ids),max(frame_ids,default=-1),len(absent),' '.join(map(str,sorted(oids-ids))), 'Unverified'))
    bad_paths.extend((id,r) for r in refs if not re.fullmatch(r'[a-z0-9_./-]+',normalize(r)))
with open('analysis-data/roster.csv','w',newline='') as handle:
    writer=csv.writer(handle)
    writer.writerow(['id','name','DAT','portrait','power','frames','highest_frame','absent_asset_refs','unlisted_opoint_ids','gameplay_status'])
    writer.writerows(reports)
with open('analysis-data/missing-asset-references.tsv','w') as handle:
    for row in missing: print(*row,sep='\t',file=handle)
summary=dict(objects=len(rows),fighters=len(reports),backgrounds=len(backgrounds),
             duplicate_ids={i:n for i,n in collections.Counter(i for i,_,_ in rows).items() if n>1},
             missing_refs=len(missing),missing_defs=[x for x in missing if x[2]=='definition'],
             nonstandard_paths=bad_paths, properties=dict(properties), high_states=dict(transforms),
             rank_count=sum(bool(x[4]) for x in reports))
Path('analysis-data/audit.json').write_text(json.dumps(summary,indent=2))
print({k:v for k,v in summary.items() if k not in {'properties','high_states','nonstandard_paths'}})
print([(x[0],x[1],x[4],x[6]) for x in reports[:35]])
