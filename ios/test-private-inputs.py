#!/usr/bin/env python3
"""Portable tests use original synthetic headers only."""
import importlib.util
import pathlib
import struct
import subprocess
import sys
import tempfile
import unittest

ROOT=pathlib.Path(__file__).resolve().parent
spec=importlib.util.spec_from_file_location("prepare_inputs",ROOT/"prepare-inputs.py")
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)

class Check(unittest.TestCase):
    def test_synthetic_is_never_supported(self):
        with tempfile.TemporaryDirectory() as d:
            p=pathlib.Path(d)/"Fallout3.exe"
            b=bytearray(512);b[:2]=b"MZ";struct.pack_into("<I",b,60,128)
            b[128:132]=b"PE\0\0";struct.pack_into("<H",b,132,0x14c)
            struct.pack_into("<H",b,148,224);struct.pack_into("<H",b,152,0x10b)
            struct.pack_into("<I",b,168,0x1000);struct.pack_into("<I",b,180,0x400000)
            p.write_bytes(b)
            r=m.inspect_exe(p)
            self.assertEqual(r["entry"],"0x401000");self.assertFalse(r["supported"])
            run=subprocess.run([sys.executable,str(ROOT/"prepare-inputs.py"),"--exe",str(p),"--check-only"],capture_output=True,text=True)
            self.assertEqual(run.returncode,2);self.assertIn('"supported": false',run.stdout)
            p.write_bytes(b"bad")
            with self.assertRaises(ValueError):m.inspect_exe(p)
    def test_windows_quoting(self):
        cmd=m.windows_batch_command(r"C:\Windows\System32\cmd.exe",[r"C:\Program Files\Ghidra\support\analyzeHeadless.bat",r"C:\Private Work","FO3Local"])
        self.assertIn(' /d /v:off /s /c ""C:',cmd);self.assertIn('"FO3Local""',cmd)
        with self.assertRaises(ValueError):m.windows_batch_command("cmd.exe",["bad%PATH%"])
    def test_help(self):
        for name in ("prepare-inputs.py","link-inputs.py"):
            subprocess.run([sys.executable,str(ROOT/name),"--help"],capture_output=True,check=True)
if __name__=="__main__":unittest.main()
