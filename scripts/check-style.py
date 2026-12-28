from pathlib import Path
import os
from openpyxl import load_workbook
from zipfile import ZipFile
base=Path(os.environ['RUNNER_TEMP'])/'KongSheets-smoke'
file=base/'roundtrip-style.xlsx'
w=load_workbook(file, rich_text=True)
s=w.active
assert s.freeze_panes=='C3' and s.row_dimensions[3].hidden and s.column_dimensions['D'].hidden
assert w['备份'].sheet_state=='hidden'
assert s['A2'].hyperlink.target=='https://example.org/?a=1&b=2'
assert s['A3'].hyperlink.target=='file:///Users/example/notes.pdf'
assert s['B2'].number_format=='¥#,##0.00'
assert s['B2'].border.bottom.style=='double'
assert s['B2'].border.bottom.color.rgb=='FF176856'
assert str(s['F2'].value)=='重点文献' and s['F2'].value[0].font.b
assert s['F2'].value[0].font.color.rgb=='FFAB382C'
assert s['A1'].comment.text=='核对'
assert len(s._images)==len(s._charts)==1
with ZipFile(file) as z:
    assert z.read('xl/media/photo1_0.png')==(base/'plot0.png').read_bytes()
print('External workbook round trip verified: panes, visibility, links, custom number, edge, rich text, chart, note and image bytes')
assert s['B2'].alignment.vertical=='top' and s['B2'].alignment.indent==1
assert s['B2'].alignment.textRotation==20 and s['B2'].alignment.shrinkToFit
assert s['B2'].font.underline=='double' and s['B2'].font.strike
assert s['F2'].value[0].font.rFont=='Georgia' and s['F2'].value[0].font.sz==16
print("Extended styles verified: alignment, indent, rotation, shrink, underline, strike and rich run font")

assert s.protection.sheet and s['B2'].protection.locked and not s['G2'].protection.locked
ranges={str(v.sqref) for v in s.data_validations.dataValidation if v.formula1=='"到课,请假,缺勤"'}
assert {'G2:G8','H2:H8'} <= ranges
print("Verified sheet protection, editable input cells and multiple validation areas")
assert s['I2'].font.color.rgb=='FF4F81BD',s['I2'].font.color
assert s['I2'].fill.fgColor.rgb=='FF808080',s['I2'].fill.fgColor
assert s['I2'].border.left.color.rgb=='FFC0504D',s['I2'].border.left.color
assert s.sheet_properties.tabColor.rgb=='FF4F81BD'
print("Verified theme and tint conversion for font, fill, border and sheet tab")
