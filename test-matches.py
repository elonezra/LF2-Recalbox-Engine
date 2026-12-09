from pathlib import Path
import subprocess,time
menu='%a,,%a,*4,'
versus=menu+'$12,,$12$22,,$1r$2d,,$12$22,,$12$22,*155,$12,,$1u,,$1u,,$12,'
coop=menu+'$1d,,$12,,$12$22,,$1r$2d,,$12$22,*155,$12,,$1u,,$1u,,$12,'
transforms=menu+'$12,,$12$22,,'+('$1r$2r,,'*4)+'$12$22,,$12$22,*155,$12,,$1u,,$1u,,$12,'
for name,trace in {
 'versus':versus+'*40,$11,,$1r,,$12,*120',
 'stage-coop':coop+'*180,$12$22,*40',
 'special-input':transforms+'*20,$11,,$1r,,$12,,$21,,$2d,,$20,*130',
}.items():
 start=time.monotonic()
 command=['sh','trace.sh',trace]
 with open(f'diagnostics/{name}.log','w') as log:
  run=subprocess.Popen(command,stdout=log,stderr=subprocess.STDOUT)
  peak=0
  while run.poll() is None:
   try:
    for line in Path(f'/proc/{run.pid}/status').read_text().splitlines():
     if line.startswith('VmHWM:'): peak=max(peak,int(line.split()[1]))
   except FileNotFoundError:
    pass
   time.sleep(.015)
  print(f'exit={run.returncode} wall_seconds={time.monotonic()-start:.3f} sampled_peak_rss_kib={peak}',file=log)
