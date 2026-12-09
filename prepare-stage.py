from pathlib import Path
import re
root=Path('inspect/LF2 All-In-Ultimate/LF2-All-In-Ultimate/data/stage')
key=b'SiuHungIsAGoodBearBecauseHeIsVeryGood'
def converted(name,offset):
    data=(root/(name+'.dat')).read_bytes()
    text=bytes((x-key[i%len(key)])%256 for i,x in enumerate(data[123:],123)).decode('latin1')
    text=re.sub(r'(?m)#.*$', '', text)
    return re.sub(r'(<stage>\s*id:\s*)(\d+)',lambda m:m[1]+str(int(m[2])+offset),text)
result=[]
for stage in range(1,6):
    level=(stage-1)*10
    result.append(converted(f'stage{stage}',level))
    if stage>=3:
        result.append(converted(f'stage{stage}boss',level+5))
result.append(converted('survival',50))
Path('analysis-data/ultimate-stage.txt').write_bytes('\n'.join(result).encode('latin1'))
