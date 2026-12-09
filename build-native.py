from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import os, subprocess

root=Path.cwd()
src=root/'OpenLF2-1.2.0'
sdk=root/'sdk'
lib=sdk/'usr/lib/aarch64-linux-gnu'
build=root/'build'
build.mkdir(exist_ok=True)
(build/'openlf2_build_info.hpp').write_text('#define OPENLF2_BUILD_LABEL "1.2.0 Ultimate"\n#define OPENLF2_BUILD_COMMIT "local"\n')
p='/recalbox/share/roms/ports/openlf2/runtime/libs.aarch64'
env={**os.environ, 'LD_LIBRARY_PATH':f'{lib}:/usr/lib', 'PATH':f'{sdk}/usr/bin:'+os.environ['PATH']}
cmd=[sdk/'usr/bin/aarch64-linux-gnu-g++-14', '-O2','-std=c++23','-pthread',f'--sysroot={sdk}',
     '-DOPENLF2_DEFAULT_JIT=0', '-I'+str(src/'include'), '-I'+str(build),
     '-I'+str(root/'SDL-release-3.4.0/include'), '-I'+str(sdk/'usr/include/luajit-2.1'),
     '-isystem',str(sdk/'usr/include/aarch64-linux-gnu')]
paths=[]
for d in ('core','engine','resources','app','adapters/compression','adapters/crypto','adapters/luajit','adapters/network','adapters/curl','adapters/ffmpeg','adapters/sdl'):
    paths.extend(f for f in sorted((src/'src'/d).glob('*.cpp')) if f.name not in {'text_renderer.cpp','haptics_android.cpp','haptics_web.cpp'})
def compile_cpp(path):
    obj=build/(path.stem+'.o')
    if not obj.exists() or path.stat().st_mtime > obj.stat().st_mtime:
        subprocess.run([*cmd,'-c',path,'-o',obj],check=True,env=env)
    return obj
with ThreadPoolExecutor(3) as pool:
    objects=list(pool.map(compile_cpp,paths))
libs=[Path(p)/name for name in ('libSDL3.so.0','libavformat.so.61','libavcodec.so.61','libavutil.so.59','libswresample.so.5')]
libs.extend(Path('/usr/lib')/name for name in ('libluajit-5.1.so','libcrypto.so','libcurl.so','libbz2.so','libz.so','libzip.so.5'))
subprocess.run([*cmd,*objects,*libs,'/lib/libm.so.6','-Wl,-rpath-link,/usr/lib:/lib','-Wl,-z,max-page-size=65536','-o',build/'openlf2.aarch64'],check=True,env=env)
