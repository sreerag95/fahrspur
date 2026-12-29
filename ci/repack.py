import zipfile,plistlib,sys,os,time
src,dst,ver,web=sys.argv[1:5];A='Payload/Fahrspur.app/'
new={f:open(os.path.join(web,f),'rb').read() for f in sorted(os.listdir(web)) if not f.startswith('_')}
zi=zipfile.ZipFile(src);zo=zipfile.ZipFile(dst,'w',zipfile.ZIP_DEFLATED,compresslevel=6);done=set()
for i in zi.infolist():
    n=i.filename;d=zi.read(n)
    if n.startswith(A+'web/') and n[len(A)+4:] in new:d=new[n[len(A)+4:]];done.add(n[len(A)+4:])
    elif n in(A+'Info.plist',A+'PlugIns/FahrspurLive.appex/Info.plist'):
        fmt=plistlib.FMT_BINARY if d[:6]==b'bplist' else plistlib.FMT_XML;p=plistlib.loads(d);print(n,p['CFBundleShortVersionString'],'->',ver);p['CFBundleShortVersionString']=ver;d=plistlib.dumps(p,fmt=fmt)
    zo.writestr(i,d,compress_type=i.compress_type)
for f in new:
    if f not in done:
        z=zipfile.ZipInfo(A+'web/'+f,time.localtime()[:6]);z.external_attr=0o100644<<16;zo.writestr(z,new[f],compress_type=zipfile.ZIP_DEFLATED);print('added',f)
zo.close();print(os.path.getsize(dst))
