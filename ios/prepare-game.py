#!/usr/bin/env python3
"""Owner-local Fallout 3 translation and iPhoneOS build. No downloads or uploads."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys

ROOT=Path(__file__).resolve().parents[1]
EDITIONS={
 "df9f0e1ec2c5413a9cef2db2dde6d926b99707d528049af4eb15538587d55f99":"fallout3",
 "c3f97c2255fa041a851c17cf372d69aaadd8694e2dc4230ba556001bbfbd2f3e":"fallout3-steam",
}
def sha(p):
    h=hashlib.sha256()
    with p.open("rb") as stream:
        for chunk in iter(lambda:stream.read(1<<20),b""):h.update(chunk)
    return h.hexdigest()
def outside(p):
    return p!=ROOT and ROOT not in p.parents
def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--exe",type=Path,required=True,help="Your supported original Fallout3.exe")
    parser.add_argument("--headless",type=Path,required=True,help="Installed Ghidra support/analyzeHeadless")
    parser.add_argument("--out",type=Path,required=True,help="New private work directory outside the repository")
    parser.add_argument("--jobs",type=int,default=2)
    parser.add_argument("--codec-prefix",type=Path,help="Optional validated iOS 16 Ogg/Vorbis build prefix")
    args=parser.parse_args()
    exe=args.exe.resolve(); headless=args.headless.resolve(); out=args.out.resolve()
    if not outside(out) or not outside(exe) or out.exists():parser.error("Original EXE and new output must be outside Git repository")
    if not exe.is_file() or exe.name.lower()!="fallout3.exe":parser.error("Select your original Fallout3.exe")
    if not headless.is_file() or not os.access(headless,os.X_OK):parser.error("Ghidra analyzeHeadless must already be installed")
    if not 1<=args.jobs<=8:parser.error("--jobs must be 1..8")
    digest=sha(exe); edition=EDITIONS.get(digest)
    if not edition:parser.error("Unsupported executable SHA-256; no patching or DRM bypass is performed")
    if platform.system()!="Darwin":parser.error("Full Xcode on macOS is required for the local iPhoneOS build")
    subprocess.run(["xcrun","--sdk","iphoneos","--show-sdk-path"],check=True)
    symbols=ROOT/"symbols"/edition
    meta=json.loads((symbols/"metadata.json").read_text())
    if meta["sha256"]!=digest:raise ValueError("Symbol metadata identity mismatch")
    for p in (symbols/"functions.tsv",symbols/"jumptables.tsv",symbols/"extra_entries.json",ROOT/"tools/ghidra/ApplyMetadataAndDump.java"):
        if not p.is_file():raise ValueError(f"Missing metadata: {p.name}")
    os.umask(0o077)
    out.mkdir(parents=True,exist_ok=False)
    local=out/"Fallout3.exe";shutil.copyfile(exe,local)
    if sha(local)!=digest:raise ValueError("EXE changed while copying")
    stages=out/"BuildState.json"
    def state(stage,status):
        temp=out/"BuildState.tmp";temp.write_text(json.dumps({"version":"0.18.0","edition":edition,"sha256":digest,"stage":stage,"status":status},indent=2));temp.replace(stages)
    def step(stage,cmd,env=None):
        state(stage,"running");print(stage,flush=True)
        try:
            with (out/(stage+".log")).open("w") as log:
                subprocess.run([str(x) for x in cmd],cwd=out,env=env,stdout=log,stderr=subprocess.STDOUT,check=True)
        except Exception:
            state(stage,"failed");raise
        state(stage,"completed")
    project=out/"ghidra";project.mkdir();config=out/"ghidra-config";config.mkdir()
    pcode=out/"all.jsonl";generated=out/"generated"
    env=os.environ.copy();env.update(XDG_CONFIG_HOME=str(config),GHIDRA_HEADLESS_MAXMEM="4G")
    step("ghidra",[headless,project,"FO3Local","-import",local,"-noanalysis","-scriptPath",ROOT/"tools/ghidra","-postScript","ApplyMetadataAndDump.java",symbols,pcode,"-log",out/"ghidra.log","-scriptlog",out/"ghidra-script.log"],env)
    step("translate",[sys.executable,ROOT/"tools/translate/emit.py",pcode,generated,"--extra",symbols/"extra_entries.json"])
    report=json.loads((generated/"emit_report.json").read_text())
    print(f"Emitted entries: {report['emitted']}; skipped functions: {report['skipped']} (not all guest paths may work)",flush=True)
    archive=out/"private-inputs.zip"
    step("pack",[sys.executable,ROOT/"tools/game_inputs.py","pack","--exe",local,"--generated",generated,"--generator",ROOT/"tools/translate/emit.py","--out",archive])
    inputs=out/"inputs"
    step("validate-inputs",[sys.executable,ROOT/"tools/game_inputs.py","unpack",archive,inputs,"--archive-sha256",sha(archive),"--exe-sha256",digest])
    aot=out/"aot"
    step("compile-aot",[sys.executable,ROOT/"ios/build-aot.py",inputs,"--out",aot,"--jobs",str(args.jobs)])
    link_env=os.environ.copy()
    if args.codec_prefix:link_env["FO3_CODEC_PREFIX"]=str(args.codec_prefix.resolve())
    step("link-native-host",["bash",ROOT/"ios/build-native-host.sh","--private-aot",aot,"--out",out/"native-host"],link_env)
    receipt=json.loads((out/"native-host/PrivateBuild.json").read_text())
    ipa=out/"native-host/Fallout3-iOS-0.18.0-private-unsigned.ipa"
    if receipt["exe_sha256"]!=digest or sha(ipa)!=receipt["ipa_sha256"] or not receipt["aot_linked"]:raise ValueError("Private build receipt mismatch")
    state("complete","unsigned-private-ipa-built")
    print("Private IPA:",ipa)
    print("Build receipt:",out/"native-host/PrivateBuild.json")
    print("Requires owner signing, matching imported game data and physical-device validation.")
if __name__=="__main__":main()
