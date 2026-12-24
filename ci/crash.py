import json,sys
t=open(sys.argv[1]).read();h,b=t.split("\n",1);j=json.loads(b)
print(j.get("exception"),j.get("termination"),str(j.get("asi"))[:900],str(j.get("lastExceptionBacktrace"))[:300])
im=j["usedImages"]
for th in j["threads"]:
    if th.get("triggered"):
        for f in th["frames"][:28]:print(im[f["imageIndex"]].get("name"),f.get("symbol"),f.get("symbolLocation"))
