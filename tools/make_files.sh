#!/bin/bash
# Makes every data file of the demo and the self-test again: needs Python 3 with numpy and Pillow.
set -e
export PYTHONDONTWRITEBYTECODE=1
cd "$(dirname "$0")/.."
out=source/GMCutoutPlayer_gml/datafiles
mkdir -p $out
python tools/character/make_ticko.py $out
python tools/character/make_tricky.py $out
python tools/reference/reference.py golden $out/ticko.spla $out/ticko.golden.json 11
python tools/reference/reference.py golden $out/tricky.spla $out/tricky.golden.json 1
python tools/reference/reference.py small $out/ticko.spla $out/ticko.pictures.json 0,0,0 0,0,31 0,1,6 1,2,10 2,4,3 1,3,13 2,5,6
python tools/reference/reference.py small $out/tricky.spla $out/tricky.pictures.json -1,0,0 0,0,4 1,0,7 1,1,3 2,1,5
