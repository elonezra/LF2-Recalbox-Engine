#!/usr/bin/env python3
"""Read-only inventory of native pickup items in a local Ultimate archive."""
import argparse, json, re
from zipfile import ZipFile
KEY=b"SiuHungIsAGoodBearBecauseHeIsVeryGood"
def canon(p): return re.sub(r"/+", "/", p.replace("\\","/")).lower()
def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("assets_zip")
    args=ap.parse_args()
    with ZipFile(args.assets_zip) as z:
        paths={canon(i.filename):i for i in z.infolist()}
        def read(p):
            i=paths[canon(p)]
            if i.file_size>1024*1024: raise ValueError("definition exceeds 1 MiB")
            b=z.read(i)
            if p.lower().endswith(".dat"):
                b=bytes((b[n]-KEY[n%len(KEY)])%256 for n in range(123,len(b)))
            return b.decode("latin-1")
        src=read("data/data.txt")
        section=re.search(r"<object>(.*?)<object_end>",src,re.S)
        if not section: raise ValueError("missing object section")
        out=[]
        for line in section[1].splitlines():
            m=re.search(r"id:\s*(\d+)\s+type:\s*(\d+)\s+file:\s*(\S+)",line.split("#",1)[0])
            if not m: continue
            id_,kind,path=m.groups()
            if int(kind) not in (1,2,4,6): continue
            row={"id":int(id_),"type":int(kind),"path":path}
            try:
                d=read(path)
                h=re.search(r"<bmp_begin>(.*?)<bmp_end>",d,re.S)
                row["name"]=re.search(r"(?<!\S)name:\s*(\S+)",h[1])[1] if h and re.search(r"(?<!\S)name:\s*(\S+)",h[1]) else None
                row["sprites"]=re.findall(r"(?<!\S)file\([^)]*\):\s*(\S+)",h[1] if h else d)
                row["status"]="read"
            except (ValueError,KeyError) as e: row["status"]=str(e)
            row["football_hint"]=bool(re.search(r"soccer|football|foot.?ball|fussball|كرة|ball",str(row),re.I))
            out.append(row)
        print(json.dumps(out,indent=2,ensure_ascii=True))
if __name__=="__main__": main()
