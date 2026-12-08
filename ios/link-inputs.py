#!/usr/bin/env python3
"""Compile owner-local transferred inputs on a Mac with full Xcode."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import subprocess
import sys

ROOT=Path(__file__).resolve().parents[1]
KNOWN={
 "df9f0e1ec2c5413a9cef2db2dde6d926b99707d528049af4eb15538587d55f99",
 "c3f97c2255fa041a851c17cf372d69aaadd8694e2dc4230ba556001bbfbd2f3e",
}
def sha(path):
    h=hashlib.sha256()
    with path.open("rb") as f:
        for block in iter(lambda:f.read(1<<20),b""):h.update(block)
    return h.hexdigest()
def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--archive",required=True,type=Path)
    p.add_argument("--receipt",required=True,type=Path)
    p.add_argument("--out",required=True,type=Path)
    p.add_argument("--jobs",default=2,type=int)
    p.add_argument("--codec-prefix",type=Path)
    a=p.parse_args()
    archive,receipt,out=(x.resolve() for x in (a.archive,a.receipt,a.out))
    if any(x==ROOT or ROOT in x.parents for x in (archive,receipt,out)) or out.exists():p.error("Use original private inputs and a new output outside Git")
    if not 1<=a.jobs<=8:p.error("--jobs must be 1..8")
    if platform.system()!="Darwin":p.error("Full macOS Xcode is required for ARM64 iPhoneOS compilation")
    meta=json.loads(receipt.read_text(encoding="utf-8"))
    if meta.get("exe_sha256") not in KNOWN or meta.get("archive_bytes")!=archive.stat().st_size or meta.get("archive_sha256")!=sha(archive):p.error("Transfer receipt does not match supported input archive")
    subprocess.run(["xcrun","--sdk","iphoneos","--show-sdk-path"],check=True)
    os.umask(0o077);out.mkdir(parents=True,exist_ok=False)
    def state(stage,status):
        temp=out/"BuildState.tmp";temp.write_text(json.dumps({"tool_version":"0.18.1","stage":stage,"status":status,"exe_sha256":meta["exe_sha256"]},indent=2),encoding="utf-8");temp.replace(out/"BuildState.json")
    def step(stage,cmd,env=None):
        state(stage,"running");print(stage,flush=True)
        try:
            with (out/(stage+".log")).open("wb") as log:
                subprocess.run([str(x) for x in cmd],cwd=out,env=env,stdout=log,stderr=subprocess.STDOUT,check=True)
        except Exception:
            state(stage,"failed");raise
        state(stage,"completed")
    inputs=out/"inputs";aot=out/"aot";host=out/"native-host"
    step("validate-inputs",[sys.executable,ROOT/"tools/game_inputs.py","unpack",archive,inputs,"--archive-sha256",meta["archive_sha256"],"--exe-sha256",meta["exe_sha256"]])
    step("compile-aot",[sys.executable,ROOT/"ios/build-aot.py",inputs,"--out",aot,"--jobs",str(a.jobs)])
    env=os.environ.copy()
    if a.codec_prefix:env["FO3_CODEC_PREFIX"]=str(a.codec_prefix.resolve())
    step("link-native-host",["bash",ROOT/"ios/build-native-host.sh","--private-aot",aot,"--out",host],env)
    built=json.loads((host/"PrivateBuild.json").read_text(encoding="utf-8"))
    ipa=host/"Fallout3-iOS-0.18.0-private-unsigned.ipa"
    if built["exe_sha256"]!=meta["exe_sha256"] or built["ipa_sha256"]!=sha(ipa) or not built["aot_linked"]:raise ValueError("Final build receipt mismatch")
    state("complete","unsigned-private-ipa-built")
    print("Owner-local IPA:",ipa)
    print("Requires owner signing, matching imported game data and physical-device validation.")
if __name__=="__main__":main()
