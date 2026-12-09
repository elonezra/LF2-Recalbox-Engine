from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import re, subprocess, urllib.request
base='https://ftp.debian.org/debian/pool/'
index={}
def fetch(spec):
    directory, name, version=spec
    url=base+directory+'/'
    html=urllib.request.urlopen(url,timeout=15).read().decode()
    options=re.findall(r'href="('+re.escape(name)+r'_[^"]+_(?:arm64|all)\.deb)"',html)
    options=[x for x in options if version in x]
    if not options: return print(name,'missing',flush=True)
    package=options[-1]
    subprocess.run(['curl','-fsSL',url+package,'-o','dl/'+package],check=True)
    print(package,flush=True)
specs=[]
def add(directory, version, names):
    specs.extend((directory,n,version) for n in names.split())
add('main/g/gcc-14','14.2.0-19','g++-14 gcc-14 g++-14-aarch64-linux-gnu gcc-14-aarch64-linux-gnu cpp-14-aarch64-linux-gnu libgcc-14-dev libstdc++-14-dev')
add('main/b/binutils','2.44-3','binutils-aarch64-linux-gnu libbinutils libctf0 libctf-nobfd0 libsframe1')
add('main/g/glibc','2.36','libc6-dev')
add('main/l/linux','6.1','linux-libc-dev')
add('main/i/isl','0.27','libisl23')
add('main/m/mpfr4','4.2','libmpfr6')
add('main/m/mpclib3','1.3','libmpc3')
add('main/f/ffmpeg','7.1','libavcodec-dev libavformat-dev libavutil-dev libswresample-dev')
add('main/l/luajit','2.1','libluajit-5.1-dev')
add('main/o/openssl','3.0','libssl-dev')
add('main/c/curl','7.88','libcurl4-openssl-dev')
add('main/b/bzip2','1.0.8','libbz2-dev')
add('main/z/zlib','1.2.13','zlib1g-dev')
with ThreadPoolExecutor(8) as pool:
    for _ in pool.map(fetch,specs): pass
