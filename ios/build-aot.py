#!/usr/bin/env python3
"""Build a private ARM64 static archive from verified local MacBeth translation inputs.
Builds a private archive only. Use build-native-host.sh --private-aot for experimental linking; never publish game code."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import os
from pathlib import Path
import re
import struct
import subprocess

KNOWN={
    "df9f0e1ec2c5413a9cef2db2dde6d926b99707d528049af4eb15538587d55f99":"GOG 1.7.0.3",
    "c3f97c2255fa041a851c17cf372d69aaadd8694e2dc4230ba556001bbfbd2f3e":"Steam 1.7.0.4",
}
ROOT=Path(__file__).resolve().parents[1]
def sha(path):
    with path.open("rb") as f:
        h=hashlib.sha256()
        for block in iter(lambda:f.read(1024*1024),b""):h.update(block)
    return h.hexdigest()
def run(*args):
    subprocess.run([str(x) for x in args],check=True)
def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("inputs",type=Path,help="private extracted input package produced by tools/game_inputs.py")
    p.add_argument("--out",type=Path,required=True,help="new private directory outside the repository")
    p.add_argument("--jobs",type=int,default=2)
    a=p.parse_args()
    if not 1<=a.jobs<=8:p.error("--jobs must be 1..8")
    os.umask(0o077)
    src=a.inputs.resolve();out=a.out.resolve()
    if src==ROOT or ROOT in src.parents:raise ValueError("Keep original and generated inputs outside repository")
    if out==ROOT or ROOT in out.parents:raise ValueError("Keep generated game code outside the public repository")
    exe=src/"Fallout3.exe";gen=src/"generated"
    manifest=json.loads((src/"input-manifest.json").read_text())
    if manifest["recompiler_commit"]!="ff8e0d791e3e1f0148a2245c12c7706855e66926":raise ValueError("Unexpected recompiler identity")
    units=sorted(gen.glob("tu_*.c"))
    if not units:raise ValueError("No translated game units")
    sources=[gen/"table.c",gen/"stubs.c",*units]
    expected={f.relative_to(src).as_posix() for f in [exe,*sources]}
    actual=set(manifest["files"])
    if actual not in (expected,expected|{"diagnostic-fixtures.json"}):raise ValueError("Input file set mismatch")
    for f in [exe,*sources]:
        if f.is_symlink() or not f.is_file():raise ValueError(f"Invalid input {f.name}")
        record=manifest["files"][f.relative_to(src).as_posix()]
        if f.stat().st_size!=record["bytes"] or sha(f)!=record["sha256"]:raise ValueError(f"Input digest mismatch: {f.name}")
    digest=sha(exe)
    if digest not in KNOWN:raise ValueError("Unsupported Fallout 3 executable")
    with exe.open("rb") as f:
        f.seek(0x3c);pe=struct.unpack("<I",f.read(4))[0]
        f.seek(pe+24+16);entry=struct.unpack("<I",f.read(4))[0]
        f.seek(pe+24+28);base=struct.unpack("<I",f.read(4))[0]
    table=(gen/"table.c").read_text()
    match=re.search(r"rt_fn_addr\[\]\s*=\s*\{([^}]*)\}",table)
    if not match:raise ValueError("No generated dispatch address table")
    addresses=[int(x.strip().rstrip("uU"),16) for x in match.group(1).split(",") if x.strip()]
    count=re.search(r"const int rt_fn_count\s*=\s*(\d+)\s*;",table)
    pointers=re.search(r"rt_fn_ptr\[\]\s*=\s*\{([^}]*)\}",table)
    if not count or not pointers or int(count.group(1))!=len(addresses) or len([x for x in pointers.group(1).split(",") if x.strip()])!=len(addresses):raise ValueError("Dispatch table count mismatch")
    if addresses!=sorted(set(addresses)) or base+entry not in addresses:raise ValueError("Entry missing or invalid dispatch table")
    sdk=subprocess.check_output(["xcrun","--sdk","iphoneos","--show-sdk-path"],text=True).strip()
    out.mkdir(parents=True,exist_ok=False)
    def compile_one(f):
        o=out/(f.stem+".o")
        run("xcrun","--sdk","iphoneos","clang","-target","arm64-apple-ios16.0","-isysroot",sdk,
            "-O1","-std=gnu11","-DFNV_GAME_FALLOUT3","-I",ROOT/"upstream/recomp","-I",gen,"-c",f,"-o",o)
        return o
    with ThreadPoolExecutor(max_workers=a.jobs) as pool:
        objects=list(pool.map(compile_one,sources))
    listing=out/"objects.txt";listing.write_text("\n".join(str(o) for o in objects)+"\n")
    archive=out/"libFallout3AOT.a"
    run("xcrun","--sdk","iphoneos","libtool","-static","-o",archive,"-filelist",listing)
    (out/"AOTIdentity.json").write_text(json.dumps({"edition":KNOWN[digest],"exe_sha256":digest,"entry":base+entry,
        "functions":len(addresses),"archive_sha256":sha(archive),"linked":False},indent=2))
    print("Private ARM64 archive built. Not a playable iOS application.")
if __name__=="__main__":main()
