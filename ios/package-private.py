#!/usr/bin/env python3
"""Package a locally linked game app. No signing, uploading or game data bundling."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import tempfile
import zipfile

ROOT=Path(__file__).resolve().parents[1]
def sha(path):
    h=hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda:f.read(1<<20),b""):h.update(chunk)
    return h.hexdigest()
def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--app",type=Path,required=True)
    p.add_argument("--identity",type=Path,required=True)
    p.add_argument("--out",type=Path,required=True)
    a=p.parse_args()
    app=a.app.resolve();out=a.out.resolve();identity=a.identity.resolve()
    for path in (app,out,identity):
        if path==ROOT or ROOT in path.parents:p.error("Keep all private files outside the repository")
    if app.name!="Fallout3NativeHost.app" or not app.is_dir() or not out.is_dir():p.error("Invalid local app/output")
    meta=json.loads(identity.read_text())
    known={"df9f0e1ec2c5413a9cef2db2dde6d926b99707d528049af4eb15538587d55f99","c3f97c2255fa041a851c17cf372d69aaadd8694e2dc4230ba556001bbfbd2f3e"}
    if meta["exe_sha256"] not in known:p.error("Not a supported private AOT identity")
    plist=plistlib.loads((app/"Info.plist").read_bytes())
    if plist.get("CFBundleExecutable")!="Fallout3NativeHost" or plist.get("CFBundleShortVersionString")!="0.18.0":p.error("Unexpected application version")
    allowed={"Fallout3NativeHost","Info.plist","Licenses/ogg-COPYING","Licenses/vorbis-COPYING"}
    for item in app.rglob("*"):
        if item.is_symlink():p.error("Symlink in app")
        if item.is_file() and item.relative_to(app).as_posix() not in allowed:p.error("Unexpected application file: "+item.name)
    binary=app/"Fallout3NativeHost"
    if subprocess.check_output(["xcrun","lipo","-archs",binary],text=True).strip()!="arm64":p.error("Not arm64")
    platform=subprocess.check_output(["xcrun","vtool","-show-build",binary],text=True)
    if not any(line.split()==["platform","IOS"] for line in platform.splitlines()):p.error("Not an iPhoneOS executable")
    symbols=subprocess.check_output(["xcrun","nm","-gU",binary],text=True)
    names={line.split()[-1] for line in symbols.splitlines() if line.split()}
    if not {"_rt_fn_addr","_rt_fn_ptr","_rt_fn_count"}<=names or "_fo3_host_fixture_bytes" in names or "_fo3_synthetic_entry" in names:p.error("Missing game dispatch table or synthetic fixture detected")
    ipa=out/"Fallout3-iOS-0.18.0-private-unsigned.ipa"
    receipt=out/"PrivateBuild.json"
    if ipa.exists() or receipt.exists():p.error("Private build outputs already exist")
    os.umask(0o077)
    with tempfile.TemporaryDirectory(dir=out) as d:
        stage=Path(d)/"Payload"/app.name
        shutil.copytree(app,stage)
        exe=stage/"Fallout3NativeHost"
        if subprocess.run(["codesign","-dv",exe],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL).returncode==0:
            subprocess.run(["codesign","--remove-signature",exe],check=True)
        tmp=Path(d)/"private.ipa"
        subprocess.run(["ditto","-c","-k","--keepParent",stage.parent,tmp],check=True)
        with zipfile.ZipFile(tmp) as z:
            prefix="Payload/"+app.name+"/"
            files={n[len(prefix):] for n in z.namelist() if not n.endswith("/") and n.startswith(prefix)}
            if z.testzip() is not None or not {"Fallout3NativeHost","Info.plist"}<=files or not files<=allowed:raise ValueError("Invalid IPA contents")
            if any(not n.startswith(prefix) for n in z.namelist() if not n.endswith("/")):raise ValueError("Unexpected IPA file")
        tmp.rename(ipa)
    result={"version":"0.18.0","edition":meta["edition"],"exe_sha256":meta["exe_sha256"],"entry":meta["entry"],"functions":meta["functions"],"archive_sha256":meta["archive_sha256"],"ipa_sha256":sha(ipa),"ipa_bytes":ipa.stat().st_size,"aot_linked":True,"signed":False,"game_data_bundled":False,"device_tested":False,"menu_verified":False}
    receipt.write_text(json.dumps(result,indent=2)+"\n")
    print("Owner-local unsigned IPA:",ipa)
    print("Requires owner signing and imported matching game folder. Not a verified playable port.")
if __name__=="__main__":main()
