import sys,time,statistics
t=time.perf_counter
start=t()
sys.path.insert(0,'packages')
from kokoro_onnx import Kokoro
k=Kokoro('kokoro.onnx','voices.bin')
print('load',round(t()-start,3),flush=True)
for text in ['The notes are ready.', 'Your next meeting starts in twenty minutes.', 'You have time for a coffee. Your next meeting starts in twenty minutes, and the notes are ready.']:
 times=[]
 for i in range(11):
  a=t(); buf,sr=k.create(text,voice='af_heart',speed=1.04,lang='en-us')
  times.append((t()-a)*1000)
 print(len(text),round(len(buf)/sr,2),round(times[0]),round(statistics.median(times[1:])),round(max(times[1:])),flush=True)
