import os
from pathlib import Path
from zipfile import ZipFile
from xml.etree import ElementTree
from PIL import Image
from openpyxl import load_workbook
from pptx import Presentation
from docx import Document

base = Path(os.environ['RUNNER_TEMP']) / 'KongSheets-smoke'
for i in range(11):
    with Image.open(base / f'plot{i}.png') as image:
        assert image.size == (1200, 740)
        assert len(image.convert('RGB').getcolors(1000000)) > 10
    root = ElementTree.parse(base / f'plot{i}.svg')
    assert len(root.findall('.//{http://www.w3.org/2000/svg}text')) > 2
    assert (base / f'plot{i}.pdf').read_bytes().startswith(b'%PDF')
workbook = load_workbook(base / 'plots.xlsx')
sheet = workbook.active
assert sheet['C3'].value == '=B3-2'
assert len(sheet._charts) == 11, len(sheet._charts)
c=sheet._charts[0]
assert c.y_axis.scaling.min==0 and c.y_axis.scaling.max==100 and c.y_axis.majorUnit==20
assert c.series[0].graphicalProperties.solidFill.srgbClr=="8E295C"
assert c.series[1].graphicalProperties.solidFill.srgbClr=="156288"
assert "#8E295C" in (base/"plot0.svg").read_text()
academic=load_workbook(base/"academic.xlsx")
pareto,ecdf,types=academic.worksheets
assert [types.cell(i,1).value for i in range(1,7)]==[100,2026,"00123",0.25,-105,10.01]
print("Verified numeric zeros and preserved leading-zero codes")
assert len(pareto._charts[0]._charts)==2
assert pareto["C5"].value==100,repr(pareto["C5"].value)
assert ecdf._charts[0].scatterStyle=="line"
assert ecdf["B9"].value==100,repr(ecdf["B9"].value)
print("Verified XLSX axes, custom series colors, Pareto and cumulative distribution charts")
assert len(sheet._charts[8]._charts) == 2
assert '$B$2:$B$5' in sheet._charts[0].series[0].val.numRef.f
assert sheet._charts[9].grouping=='stacked' and sheet._charts[10].grouping=='percentStacked'
assert sheet._charts[6].series[0].trendline.trendlineType=='linear'
assert sheet._charts[6].x_axis.title and sheet._charts[6].y_axis.title
assert 'R²' in (base/'plot6.svg').read_text()
with Image.open(base/'large.png') as image:
    assert image.size==(2400,1480)
with ZipFile(base/'plots.xlsx') as z:
    xml=ElementTree.fromstring(z.read('xl/worksheets/sheet1.xml'))
    assert len(xml.findall('.//{http://schemas.microsoft.com/office/spreadsheetml/2009/9/main}sparkline'))==6
print('Verified 11 chart types, axes, linear fit, sparklines and 4x PNG')
doc = Document(base / 'plot.docx')
pres = Presentation(base / 'plot.pptx')
assert len(doc.inline_shapes) == 1
assert len(pres.slides) == 1 and len(pres.slides[0].shapes) == 1
image = (base / 'plot10.png').read_bytes()
assert pres.slides[0].shapes[0].image.blob == image
with ZipFile(base / 'plot.docx') as z:
    assert z.read('word/media/chart.png') == image
print('DOCX and PPTX snapshots readable; image bytes verified')

from openpyxl import Workbook
from openpyxl.styles import Alignment
from openpyxl.chart import BarChart, Reference
from pypdf import PdfReader
pdf=PdfReader(base / "print.pdf")
assert len(pdf.pages)>=5
for page in pdf.pages[:-2]:
    assert 'Student' in page.extract_text(), page.extract_text()[:150]
assert 'ID015' in pdf.pages[1].extract_text()
assert 'ID070' in pdf.pages[-3].extract_text()
assert abs(float(pdf.pages[-1].mediabox.width)-1190.55)<1
sheet=load_workbook(base / 'print.xlsx').active
assert sheet.row_breaks.brk[0].id==15
assert sheet.print_title_rows.replace('$','')=='1:1'
assert '$A$1:$B$71' in sheet.print_area
assert sheet['A1'].alignment.wrap_text and sheet['A1'].alignment.horizontal=='center'
print("PDF text, repeated header, manual page break and Excel print settings verified")
wb=Workbook()
s=wb.active
for row in [['Name','Count'],['A',12],['B',21],['C',17]]:
    s.append(row)
s['A1'].alignment=Alignment(horizontal='center',wrap_text=True)
s.print_area='A1:B4'
s.page_setup.orientation='landscape'
s.page_setup.paperSize=s.PAPERSIZE_A3
chart=BarChart()
chart.type='col'
chart.add_data(Reference(s,min_col=2,min_row=1,max_row=4),titles_from_data=True)
chart.set_categories(Reference(s,min_col=1,min_row=2,max_row=4))
s.add_chart(chart,'D2')
wb.save(base / 'external.xlsx')

edit=load_workbook(base / 'edit.xlsx')
assert len(edit.worksheets)==3 and edit.worksheets[1]['D5'].value=='课程成绩'
assert edit.active.sheet_properties.tabColor.rgb=='FF176A51'
assert edit.active['B1'].comment.text=='确认 & 复核'
assert edit.active['C4'].value=='=B4+1'
print('External reader verified comments, tab color, sheet order and relative formulas')

analysis=load_workbook(base / 'analysis.xlsx')
assert analysis['数据透视']['D4'].value==80
assert analysis['课程']['F2'].value=='=_xlfn.XLOOKUP(80,C2:C5,A2:A5)'
cf=analysis['课程'].conditional_formatting
assert {rule.type for span in cf for rule in cf[span]}=={'colorScale','dataBar','iconSet'}
assert analysis['直方图']._charts[0].gapWidth==0
assert analysis['成绩分析']['B11'].value==0.75
print('Analytics XLSX verified independently: pivot totals, XLOOKUP, indicators, histogram and pass rate')

# A third-party workbook with two independent relationships on the same sheet.
from openpyxl.drawing.image import Image as WorkbookImage
from openpyxl.styles import Border, Side
from openpyxl.cell.rich_text import CellRichText, TextBlock
from openpyxl.cell.text import InlineFont
from openpyxl.comments import Comment
ext=load_workbook(base / 'external.xlsx')
sheet=ext.active
sheet.freeze_panes='C3'
sheet.row_dimensions[3].hidden=True
sheet.column_dimensions['D'].hidden=True
from openpyxl.styles import Font
sheet['B2'].alignment=Alignment(vertical='top', indent=1,textRotation=20,shrinkToFit=True)
sheet['B2'].font=Font(underline='double',strike=True)
sheet['B2'].number_format='¥#,##0.00'
sheet['B2'].border=Border(bottom=Side(style='double',color='FF176856'))
sheet['A1'].comment=Comment("核对", "测试")
sheet['A2'].hyperlink='https://example.org/?a=1&b=2'
sheet['A3'].hyperlink='file:///Users/example/notes.pdf'
sheet['F2']=CellRichText([TextBlock(InlineFont(b=True,color='FFAB382C',rFont='Georgia',sz=16),'重点'),'文献'])
img=WorkbookImage(base / 'plot0.png')
img.width=210
img.height=120
sheet.add_image(img,'F5')
ext.create_sheet('备份').sheet_state='hidden'
from openpyxl.styles import Protection
from openpyxl.worksheet.datavalidation import DataValidation
sheet['G2'].protection=Protection(locked=False)
sheet.protection.sheet=True
v=DataValidation(type="list", formula1='"到课,请假,缺勤"',allow_blank=True)
sheet.add_data_validation(v)
v.add('G2:G8')
v.add('H2:H8')
from openpyxl.styles import Color,PatternFill
sheet['I2']='配色'
sheet['I2'].font=Font(color=Color(theme=4))
sheet['I2'].fill=PatternFill('solid',fgColor=Color(theme=0,tint=-0.5))
sheet['I2'].border=Border(left=Side(style='thin',color=Color(theme=5)))
sheet.sheet_properties.tabColor=Color(theme=4)
ext.save(base / 'external-style.xlsx')

linked = load_workbook(base / 'linked.xlsx').worksheets[1]
assert linked['B11'].value == 100
assert linked._charts[0].series[0].yVal.numRef.f.endswith('$B$2:$B$11')
print("Verified linked scatter chart range and final cumulative percentage")
