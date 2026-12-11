"""Original diagnostic signals to exercise processing, not production sound design."""
import hashlib,json,math,random,struct,sys,wave
from pathlib import Path
out=Path(sys.argv[1]);out.mkdir(parents=True,exist_ok=True)
rate=44100
records=[]
def clip(event,variant,channels,duration,frequency,seed):
    rng=random.Random(seed);name=event.replace(".","_")+"_"+str(variant)+".wav";path=out/name
    frames=bytearray()
    for i in range(round(rate*duration)):
        t=i/rate
        envelope=min(1,t/.012)*max(0,1-t/duration)**2
        for c in range(channels):
            value=.28*envelope*(.65*math.sin(2*math.pi*(frequency+c*8)*t)+.35*rng.uniform(-1,1))
            frames.extend(struct.pack("<h",round(value*32767)))
    with wave.open(str(path),"wb") as w:
        w.setnchannels(channels);w.setsampwidth(2);w.setframerate(rate);w.writeframes(frames)
    records.append({"event":event,"variant":variant,"file":name,"sha256":hashlib.sha256(path.read_bytes()).hexdigest(),"origin":"independently generated diagnostic signal","license":"original fixture","approval":False})
for surface,frequency in (("wood",130),("tile",240),("concrete",90)):
    for v in range(3):clip("footstep."+surface,v,1,.25,frequency+v*13,frequency+v)
clip("interaction.door",0,1,.4,180,180)
clip("interface.select",0,1,.12,620,620)
clip("ambience.room",0,2,2,70,70)
(out/"sources.json").write_text(json.dumps({"status":"diagnostic","approval":False,"sources":records},indent=2))
