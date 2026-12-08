#!/usr/bin/env python3
"""Check or prepare owner-local Fallout 3 AOT inputs on Windows/macOS/Linux.
No game files are downloaded or uploaded. No iOS SDK is needed for this stage."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import struct
import subprocess
import sys

ROOT=Path(__file__).resolve().parents[1]
EDITIONS={
 "df9f0e1ec2c5413a9cef2db2dde6d926b99707d528049af4eb15538587d55f99":("GOG 1.7.0.3","fallout3"),
 "c3f97c2255fa041a851c17cf372d69aaadd8694e2dc4230ba556001bbfbd2f3e":("Steam 1.7.0.4","fallout3-steam"),
}
def sha(p):
    h=hashlib.sha256()
    with p.open("rb") as stream:
        for chunk in iter(lambda:stream.read(1<<20),b""):h.update(chunk)
    return h.hexdigest()
def outside(p):
    return p!=ROOT and ROOT not in p.parents
def inspect_exe(exe):
    size=exe.stat().st_size
    if not exe.is_file() or exe.name.lower()!="fallout3.exe" or not 512<=size<=128*1024*1024:
        raise ValueError("Select the original Fallout3.exe (regular file, at most 128 MiB)")
    with exe.open("rb") as stream:
        dos=stream.read(64)
        if dos[:2]!=b"MZ":raise ValueError("Missing DOS signature")
        pe=struct.unpack_from("<I",dos,60)[0]
        if pe<64 or pe+24+32>size:raise ValueError("Invalid PE offset")
        stream.seek(pe)
        hdr=stream.read(56)
        if hdr[:4]!=b"PE\0\0" or struct.unpack_from("<H",hdr,4)[0]!=0x14c or struct.unpack_from("<H",hdr,24)[0]!=0x10b:
            raise ValueError("Expected 32-bit x86 PE executable")
        if struct.unpack_from("<H",hdr,20)[0]<96:raise ValueError("Truncated optional header")
        ep=struct.unpack_from("<I",hdr,40)[0]
        base=struct.unpack_from("<I",hdr,52)[0]
        entry=base+ep
        if not ep or not 0x10000<=entry<0x40000000:raise ValueError("Invalid entry address")
    digest=sha(exe)
    edition=EDITIONS.get(digest)
    return {"size_bytes":size,"sha256":digest,"architecture":"x86 PE32","entry":hex(entry),"supported":edition is not None,"edition":edition[0] if edition else None,"metadata":edition[1] if edition else None}
def windows_batch_command(comspec,args):
    # Explicit cmd /s quoting. Reject expansion/control characters in all inputs.
    parts=[str(x) for x in args]
    if any(any(c in s for c in ('"','%','!','^','&','|','<','>','\r','\n')) for s in parts+[str(comspec)]):
        raise ValueError("Use simple Windows paths without shell metacharacters")
    return '"'+str(comspec)+'" /d /v:off /s /c "'+" ".join('"'+x+'"' for x in parts)+'"'
def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--exe",required=True,type=Path)
    p.add_argument("--check-only",action="store_true",help="Report identity and support; no Ghidra or compiler needed")
    p.add_argument("--headless",type=Path,help="Installed Ghidra support/analyzeHeadless or analyzeHeadless.bat")
    p.add_argument("--out",type=Path,help="New private working directory outside repository")
    a=p.parse_args()
    exe=a.exe.resolve()
    try:
        if not outside(exe):raise ValueError("Keep original EXE outside Git repository")
        info=inspect_exe(exe)
    except (OSError,ValueError) as e:
        p.error(str(e))
    print(json.dumps(info,indent=2),flush=True)
    if not info["supported"]:
        print("Unsupported EXE identity. Do not patch the binary to force compatibility.",file=sys.stderr)
        return 2
    if a.check_only:return 0
    if not a.headless or not a.out:p.error("Preparation requires --headless and --out; use --check-only first")
    headless=a.headless.resolve();out=a.out.resolve()
    if not headless.is_file():p.error("Select an installed Ghidra headless launcher")
    if os.name!="nt" and not os.access(headless,os.X_OK):p.error("Ghidra launcher is not executable")
    if not outside(out) or out.exists():p.error("Output must be new and outside Git repository")
    symbols=ROOT/"symbols"/info["metadata"]
    metadata=json.loads((symbols/"metadata.json").read_text(encoding="utf-8"))
    if metadata["sha256"]!=info["sha256"]:raise ValueError("Symbol metadata identity mismatch")
    for path in (symbols/"functions.tsv",symbols/"jumptables.tsv",symbols/"extra_entries.json",ROOT/"tools/ghidra/ApplyMetadataAndDump.java"):
        if not path.is_file():raise ValueError("Missing metadata: "+path.name)
    os.umask(0o077)
    out.mkdir(parents=True,exist_ok=False)
    local=out/"Fallout3.exe";shutil.copyfile(exe,local)
    if sha(local)!=info["sha256"]:raise ValueError("EXE changed while copying")
    def state(stage,status):
        tmp=out/"InputState.tmp"
        tmp.write_text(json.dumps({"tool_version":"0.18.1","stage":stage,"status":status,"exe_sha256":info["sha256"]},indent=2),encoding="utf-8")
        tmp.replace(out/"InputState.json")
    def step(stage,cmd,env=None):
        state(stage,"running");print(stage,flush=True)
        try:
            with (out/(stage+".log")).open("wb") as log:
                args=[str(x) for x in cmd]
                if os.name=="nt" and Path(args[0]).suffix.lower() in (".bat",".cmd"):
                    comspec=os.environ.get("ComSpec",r"C:\Windows\System32\cmd.exe")
                    subprocess.run(windows_batch_command(comspec,args),executable=comspec,cwd=out,env=env,stdout=log,stderr=subprocess.STDOUT,check=True)
                else:
                    subprocess.run(args,cwd=out,env=env,stdout=log,stderr=subprocess.STDOUT,check=True)
        except Exception:
            state(stage,"failed");raise
        state(stage,"completed")
    project=out/"ghidra";project.mkdir()
    config=out/"ghidra-config";config.mkdir()
    pcode=out/"all.jsonl";generated=out/"generated"
    env=os.environ.copy();env.update(XDG_CONFIG_HOME=str(config),GHIDRA_HEADLESS_MAXMEM="4G",PYTHONUTF8="1")
    step("ghidra",[headless,project,"FO3Local","-import",local,"-noanalysis","-scriptPath",ROOT/"tools/ghidra","-postScript","ApplyMetadataAndDump.java",symbols,pcode,"-log",out/"ghidra-engine.log","-scriptlog",out/"ghidra-script.log"],env)
    if not pcode.is_file() or not pcode.stat().st_size:raise ValueError("Ghidra returned without translation input; inspect ghidra.log")
    step("translate",[sys.executable,ROOT/"tools/translate/emit.py",pcode,generated,"--extra",symbols/"extra_entries.json"],env)
    report=json.loads((generated/"emit_report.json").read_text(encoding="utf-8"))
    if not isinstance(report["emitted"],int) or report["emitted"]<=0:raise ValueError("No generated entries")
    archive=out/"private-inputs.zip"
    step("pack",[sys.executable,ROOT/"tools/game_inputs.py","pack","--exe",local,"--generated",generated,"--generator",ROOT/"tools/translate/emit.py","--out",archive],env)
    transfer={"tool_version":"0.18.1","exe_sha256":info["sha256"],"edition":info["edition"],"archive_sha256":sha(archive),"archive_bytes":archive.stat().st_size,"emitted":report["emitted"],"skipped":report["skipped"],"compiled":False,"game_executed":False}
    (out/"TransferReceipt.json").write_text(json.dumps(transfer,indent=2)+"\n",encoding="utf-8")
    state("complete","private-inputs-prepared")
    print("Private input archive and TransferReceipt.json:",out)
    print("Transfer locally to a Mac you control. Do not commit or upload the archive. No ARM64 compilation or game execution performed.")
    return 0
if __name__=="__main__":sys.exit(main())
