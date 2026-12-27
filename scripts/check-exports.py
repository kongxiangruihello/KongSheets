import os
from pathlib import Path
from zipfile import ZipFile
from xml.etree import ElementTree
from PIL import Image
from openpyxl import load_workbook
from pptx import Presentation
from docx import Document

base = Path(os.environ['RUNNER_TEMP']) / 'KongSheets-smoke'
for i in range(9):
    with Image.open(base / f'plot{i}.png') as image:
        assert image.size == (1200, 740)
        assert len(image.convert('RGB').getcolors(1000000)) > 10
    root = ElementTree.parse(base / f'plot{i}.svg')
    assert len(root.findall('.//{http://www.w3.org/2000/svg}text')) > 2
    assert (base / f'plot{i}.pdf').read_bytes().startswith(b'%PDF')
workbook = load_workbook(base / 'plots.xlsx')
sheet = workbook.active
assert sheet['C3'].value == '=B3-2'
assert len(sheet._charts) == 9, len(sheet._charts)
assert len(sheet._charts[-1]._charts) == 2
assert '$B$2:$B$5' in sheet._charts[0].series[0].val.numRef.f
print('openpyxl read all nine charts and verified combination and linked range')
doc = Document(base / 'plot.docx')
pres = Presentation(base / 'plot.pptx')
assert len(doc.inline_shapes) == 1
assert len(pres.slides) == 1 and len(pres.slides[0].shapes) == 1
image = (base / 'plot8.png').read_bytes()
assert pres.slides[0].shapes[0].image.blob == image
with ZipFile(base / 'plot.docx') as z:
    assert z.read('word/media/chart.png') == image
print('DOCX and PPTX snapshots readable; image bytes verified')
