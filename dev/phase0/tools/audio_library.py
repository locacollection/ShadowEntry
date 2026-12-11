"""Process quarantined diagnostic audio into a candidate library with verified metadata."""
import hashlib,json,math,re,subprocess,sys
from pathlib import Path
profile,source,out=map(Path,sys.argv[1:]);out.mkdir(parents=True,exist_ok=True)
p=json.loads(profile.read_text());manifest=json.loads((source/"sources.json").read_text())
def digest(path):return hashlib.sha256(path.read_bytes()).hexdigest()
def run(*args):return subprocess.run(args,check=True,capture_output=True,text=True).stdout
def probe(path):
    d=json.loads(run("ffprobe","-v","error","-show_streams","-show_format","-of","json",str(path)))
    streams=d["streams"]
    if len(streams)!=1 or streams[0]["codec_type"]!="audio":raise ValueError("expected a single audio stream")
    return streams[0],float(d["format"]["duration"])
def peak(path):
    r=subprocess.run(["ffmpeg","-hide_banner","-nostats","-i",str(path),"-af","volumedetect","-f","null","-"],check=True,capture_output=True,text=True)
    m=re.findall(r"max_volume: ([-+0-9.]+) dB",r.stderr)
    if not m:raise ValueError("missing peak measurement")
    value=float(m[-1])
    if not math.isfinite(value):raise ValueError("nonfinite peak")
    return value
events={};seen=set()
for item in manifest["sources"]:
    event=item["event"];variant=item["variant"]
    if not re.fullmatch(r"[a-z][a-z0-9_]*\.[a-z][a-z0-9_]*",event) or type(variant)!=int or not 0<=variant<=999:raise ValueError("invalid event identifier")
    if (event,variant) in seen:raise ValueError("duplicate variant")
    seen.add((event,variant))
    category=p["categories"][event.split(".")[0]];name=item["file"]
    if Path(name).name!=name or not name.endswith(".wav"):raise ValueError("unsafe source name")
    original=source/name
    if digest(original)!=item["sha256"] or item["approval"]:raise ValueError("source integrity or approval mismatch")
    if item["origin"]!="independently generated diagnostic signal" or item["license"]!="original fixture":raise ValueError("this intake only accepts diagnostic fixtures")
    stream,duration=probe(original)
    if not 0<duration<=p["encoding"]["max_seconds"]:raise ValueError("invalid duration")
    measured=peak(original)
    if measured<=-80:raise ValueError("silent source")
    # Peak normalization is not perceived-loudness matching. Headroom for codec overshoot.
    gain=min(12,p["encoding"]["peak_dbfs"]-1-measured)
    dest=out/(event.replace(".","_")+"_"+str(variant)+".ogg")
    # Lossy encoding and resampling can introduce overshoot. Measure decoded
    # peaks and retry from the original PCM, not a previously encoded file.
    for attempt in range(4):
        run("ffmpeg","-v","error","-nostdin","-y","-i",str(original),"-map_metadata","-1","-af",f"volume={gain}dB","-ar",str(p["sample_rate_hz"]),"-ac",str(category["channels"]),"-c:a",p["encoding"]["codec"],"-q:a",str(p["encoding"]["quality"]),str(dest))
        s,d=probe(dest);post=peak(dest)
        print(json.dumps({"event":event,"variant":variant,"attempt":attempt+1,"codec":s["codec_name"],"sample_rate":s["sample_rate"],"channels":s["channels"],"source_duration":duration,"output_duration":d,"input_peak":measured,"output_peak":post,"gain_db":gain}),flush=True)
        if s["codec_name"]!="vorbis" or int(s["sample_rate"])!=p["sample_rate_hz"] or s["channels"]!=category["channels"] or abs(d-duration)>.05:
            raise ValueError("processed audio format or duration outside profile: "+dest.name)
        if post<=p["encoding"]["peak_dbfs"]+.5:break
        gain-=post-p["encoding"]["peak_dbfs"]+1.0
    else:raise ValueError("decoded audio peak exceeds profile after bounded retries: "+dest.name)
    entry=events.setdefault(event,{"bus":category["bus"],"spatial":category["spatial"],"variants":[]})
    entry["variants"].append({"variant":variant,"file":dest.name,"sha256":digest(dest),"source_sha256":item["sha256"],"duration_s":d,"channels":s["channels"],"sample_rate_hz":int(s["sample_rate"]),"peak_dbfs":post,"applied_gain_db":gain,"origin":item["origin"],"license":item["license"],"approval":False})
for event,entry in events.items():
    entry["variants"].sort(key=lambda x:x["variant"])
    if len(entry["variants"])<p["categories"][event.split(".")[0]]["variants_min"]:raise ValueError("insufficient variants")
for event in p["surface_events"].values():
    if event not in events:raise ValueError("missing surface event")
(out/"library.json").write_text(json.dumps({"profile":p["id"],"status":"diagnostic","approval":False,"events":events,"surface_events":p["surface_events"],"buses":p["buses"]},indent=2))
