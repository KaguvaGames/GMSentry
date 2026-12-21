"""Puts back what extgen's output lacks: the HTML5 file (run by tools/mac/extgen.sh; twice does no harm)."""
import pathlib
import subprocess
import sys

subprocess.check_call([sys.executable, str(pathlib.Path(__file__).resolve().parent / 'web/make_web.py')])
