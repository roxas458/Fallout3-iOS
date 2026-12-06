#!/usr/bin/env python3
"""Convert owner-local Bink movies with an already installed FFmpeg. Never uploads assets."""
import argparse
from pathlib import Path
import subprocess
import shutil
import tempfile

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--game",type=Path,required=True)
    p.add_argument("--ffmpeg",default="ffmpeg")
    a=p.parse_args()
    root=a.game.resolve()
    repo=Path(__file__).resolve().parents[1]
    if root==repo or repo in root.parents:p.error("Use a local game installation outside the repository")
    if not (root/"Fallout3.exe").is_file() or not (root/"Data").is_dir():p.error("Select your licensed Fallout 3 installation")
    ffmpeg=shutil.which(a.ffmpeg)
    if not ffmpeg:p.error("FFmpeg must already be installed")
    movies=sorted(x for x in (root/"Data").rglob("*") if x.is_file() and not x.is_symlink() and x.suffix.lower()==".bik" and x.resolve().is_relative_to(root))
    names={}
    for src in movies:
        key=src.stem.casefold()
        if key in names:p.error("Duplicate Bink filename stem: "+src.stem)
        names[key]=src
    out=root/"NativeMedia"
    if out.is_symlink():p.error("NativeMedia may not be a symlink")
    out.mkdir(exist_ok=True)
    for src in movies:
        dest=out/(src.stem+".mp4")
        if dest.exists():print("Preserved",dest.name);continue
        with tempfile.TemporaryDirectory(dir=out) as d:
            temp=Path(d)/"movie.mp4"
            subprocess.run([ffmpeg,"-nostdin","-v","error","-i",str(src),"-map","0:v:0","-map","0:a:0?","-c:v","libx264","-pix_fmt","yuv420p","-c:a","aac","-movflags","+faststart",str(temp)],check=True)
            if dest.exists():raise FileExistsError(dest)
            temp.rename(dest)
        print("Prepared",dest.name)
    print("Local movie cache:",len(movies),"sources; playback still requires device validation")
if __name__=="__main__":main()
