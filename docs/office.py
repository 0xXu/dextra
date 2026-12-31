#!/usr/bin/env python3
"""Writes the blank Office files that Dextra copies: python3 docs/office.py"""
import pathlib
import zipfile

OUT = pathlib.Path(__file__).resolve().parent.parent / "Shared" / "Blank"
HEAD = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
PKG = "http://schemas.openxmlformats.org/package/2006"
DOC = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
OOX = "application/vnd.openxmlformats-officedocument."


def rels(*items):
    rows = "".join(f'<Relationship Id="rId{i}" Type="{DOC}/{kind}" Target="{target}"/>'
                   for i, (kind, target) in enumerate(items, 1))
    return f'<Relationships xmlns="{PKG}/relationships">{rows}</Relationships>'


def save(name, main, parts):
    """parts: path -> (content type or None, xml)"""
    types = "".join(f'<Override PartName="/{p}" ContentType="{OOX}{t}+xml"/>' for p, (t, _) in parts.items() if t)
    files = {
        "[Content_Types].xml": f'<Types xmlns="{PKG}/content-types"><Default Extension="rels" '
        f'ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        f'<Default Extension="xml" ContentType="application/xml"/>{types}</Types>',
        "_rels/.rels": rels(("officeDocument", main)),
        **{p: xml for p, (_, xml) in parts.items()},
    }
    OUT.mkdir(exist_ok=True)
    with zipfile.ZipFile(OUT / name, "w", zipfile.ZIP_DEFLATED) as z:
        for path, xml in files.items():
            z.writestr(zipfile.ZipInfo(path), HEAD + xml, zipfile.ZIP_DEFLATED)


# Word: A4, one empty paragraph, and the heading styles people expect in the gallery.
W = 'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"'


def heading(n, size):
    return (f'<w:style w:type="paragraph" w:styleId="Heading{n}"><w:name w:val="heading {n}"/><w:basedOn w:val="Normal"/>'
            f'<w:next w:val="Normal"/><w:uiPriority w:val="9"/><w:qFormat/><w:pPr><w:keepNext/><w:spacing w:before="240" w:after="120"/>'
            f'<w:outlineLvl w:val="{n - 1}"/></w:pPr><w:rPr><w:b/><w:sz w:val="{size}"/><w:szCs w:val="{size}"/></w:rPr></w:style>')


save("blank.docx", "word/document.xml", {
    "word/document.xml": ("wordprocessingml.document.main", f'<w:document {W}><w:body><w:p/><w:sectPr><w:pgSz w:w="11906" w:h="16838"/>'
        '<w:pgMar w:top="1440" w:right="1800" w:bottom="1440" w:left="1800" w:header="851" w:footer="992" w:gutter="0"/>'
        '</w:sectPr></w:body></w:document>'),
    "word/styles.xml": ("wordprocessingml.styles", f'<w:styles {W}><w:docDefaults><w:rPrDefault><w:rPr>'
        '<w:rFonts w:ascii="Calibri" w:hAnsi="Calibri" w:eastAsia="DengXian" w:cs="Times New Roman"/><w:sz w:val="22"/><w:szCs w:val="22"/>'
        '<w:lang w:val="en-US" w:eastAsia="zh-CN" w:bidi="ar-SA"/></w:rPr></w:rPrDefault><w:pPrDefault/></w:docDefaults>'
        '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/><w:qFormat/></w:style>'
        + heading(1, 36) + heading(2, 30) + heading(3, 26) + '</w:styles>'),
    # Without this, Word opens the file in compatibility mode.
    "word/settings.xml": ("wordprocessingml.settings", f'<w:settings {W}><w:compat><w:compatSetting w:name="compatibilityMode" '
        'w:uri="http://schemas.microsoft.com/office/word" w:val="15"/></w:compat></w:settings>'),
    "word/_rels/document.xml.rels": (None, rels(("styles", "styles.xml"), ("settings", "settings.xml"))),
})

# Excel: one empty sheet.
S = 'xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"'
save("blank.xlsx", "xl/workbook.xml", {
    "xl/workbook.xml": ("spreadsheetml.sheet.main", f'<workbook {S} xmlns:r="{DOC}"><sheets><sheet name="Sheet1" sheetId="1" r:id="rId1"/></sheets></workbook>'),
    "xl/worksheets/sheet1.xml": ("spreadsheetml.worksheet", f'<worksheet {S}><sheetData/></worksheet>'),
    "xl/styles.xml": ("spreadsheetml.styles", f'<styleSheet {S}><fonts count="1"><font><sz val="12"/><name val="DengXian"/><family val="2"/></font></fonts>'
        '<fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills>'
        '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
        '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
        '<cellXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/></cellXfs>'
        '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>'),
    "xl/_rels/workbook.xml.rels": (None, rels(("worksheet", "worksheets/sheet1.xml"), ("styles", "styles.xml"))),
})

# PowerPoint: 16:9, one title slide, and three layouts.
A = "http://schemas.openxmlformats.org/drawingml/2006/main"
P = f'xmlns:a="{A}" xmlns:r="{DOC}" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"'
TREE = '<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/>'


def box(n, name, ph, frame=None, text="", body="<a:bodyPr/>"):
    xfrm = '<a:xfrm><a:off x="{}" y="{}"/><a:ext cx="{}" cy="{}"/></a:xfrm>'.format(*frame) if frame else ""
    geometry = '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom>' if frame else ""
    run = f'<a:r><a:rPr lang="zh-CN"/><a:t>{text}</a:t></a:r>' if text else '<a:endParaRPr lang="zh-CN"/>'
    return (f'<p:sp><p:nvSpPr><p:cNvPr id="{n}" name="{name}"/><p:cNvSpPr><a:spLocks noGrp="1"/></p:cNvSpPr><p:nvPr><p:ph {ph}/></p:nvPr></p:nvSpPr>'
            f'<p:spPr>{xfrm}{geometry}</p:spPr><p:txBody>{body}<a:lstStyle/><a:p>{run}</a:p></p:txBody></p:sp>')


def layout(kind, name, shapes):
    return ("presentationml.slideLayout", f'<p:sldLayout {P} type="{kind}" preserve="1"><p:cSld name="{name}"><p:spTree>{TREE}{shapes}</p:spTree></p:cSld>'
            '<p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sldLayout>')


def level(n, size, indent, bullet, font):
    mark = '<a:buFont typeface="Arial"/><a:buChar char="&#8226;"/>' if bullet else "<a:buNone/>"
    return (f'<a:lvl{n}pPr marL="{indent}" indent="{-228600 if bullet else 0}" algn="l"><a:lnSpc><a:spcPct val="90000"/></a:lnSpc>'
            f'<a:spcBef><a:spcPts val="{500 if bullet else 0}"/></a:spcBef>{mark}<a:defRPr sz="{size}"><a:solidFill><a:schemeClr val="tx1"/></a:solidFill>'
            f'<a:latin typeface="+{font}-lt"/><a:ea typeface="+{font}-ea"/><a:cs typeface="+{font}-cs"/></a:defRPr></a:lvl{n}pPr>')


TITLE, BODY = (838200, 365125, 10515600, 1325563), (838200, 1825625, 10515600, 4351338)
CENTER = ('<a:bodyPr anchor="b"/>', '<a:bodyPr/>')
COLORS = dict(dk2="44546A", lt2="E7E6E6", accent1="4472C4", accent2="ED7D31", accent3="A5A5A5", accent4="FFC000",
              accent5="5B9BD5", accent6="70AD47", hlink="0563C1", folHlink="954F72")
FILL = '<a:solidFill><a:schemeClr val="phClr"/></a:solidFill>'
FONT = '<a:latin typeface="Calibri"/><a:ea typeface="DengXian"/><a:cs typeface=""/>'
theme = (f'<a:theme xmlns:a="{A}" name="Office"><a:themeElements><a:clrScheme name="Office">'
         '<a:dk1><a:sysClr val="windowText" lastClr="000000"/></a:dk1><a:lt1><a:sysClr val="window" lastClr="FFFFFF"/></a:lt1>'
         + "".join(f'<a:{k}><a:srgbClr val="{v}"/></a:{k}>' for k, v in COLORS.items())
         + f'</a:clrScheme><a:fontScheme name="Office"><a:majorFont>{FONT}</a:majorFont><a:minorFont>{FONT}</a:minorFont></a:fontScheme>'
         f'<a:fmtScheme name="Office"><a:fillStyleLst>{FILL * 3}</a:fillStyleLst><a:lnStyleLst>'
         + "".join(f'<a:ln w="{w}">{FILL}</a:ln>' for w in (6350, 12700, 19050))
         + '</a:lnStyleLst><a:effectStyleLst>' + '<a:effectStyle><a:effectLst/></a:effectStyle>' * 3
         + f'</a:effectStyleLst><a:bgFillStyleLst>{FILL * 3}</a:bgFillStyleLst></a:fmtScheme></a:themeElements></a:theme>')
center = '<a:lstStyle><a:lvl1pPr marL="0" indent="0" algn="ctr"><a:buNone/><a:defRPr sz="{}"/></a:lvl1pPr></a:lstStyle>'
opening = (box(2, "标题 1", 'type="ctrTitle"', (1524000, 1122363, 9144000, 2387600), "单击此处添加标题", CENTER[0]).replace("<a:lstStyle/>", center.format(6000))
           + box(3, "副标题 2", 'type="subTitle" idx="1"', (1524000, 3602038, 9144000, 1655762), "单击此处添加副标题", CENTER[1]).replace("<a:lstStyle/>", center.format(2400)))
content = box(2, "标题 1", 'type="title"', None, "单击此处添加标题") + box(3, "内容 2", 'idx="1"', None, "单击此处添加内容")
master = (f'<p:sldMaster {P}><p:cSld><p:bg><p:bgRef idx="1001"><a:schemeClr val="bg1"/></p:bgRef></p:bg><p:spTree>{TREE}'
          + box(2, "标题 1", 'type="title"', TITLE, "单击此处添加标题", '<a:bodyPr anchor="ctr"><a:normAutofit/></a:bodyPr>')
          + box(3, "正文 2", 'type="body" idx="1"', BODY, "单击此处添加内容", '<a:bodyPr><a:normAutofit/></a:bodyPr>')
          + '</p:spTree></p:cSld><p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" '
          'accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/><p:sldLayoutIdLst>'
          + "".join(f'<p:sldLayoutId id="{2147483648 + i}" r:id="rId{i}"/>' for i in (1, 2, 3))
          + f'</p:sldLayoutIdLst><p:txStyles><p:titleStyle>{level(1, 4400, 0, False, "mj")}</p:titleStyle><p:bodyStyle>'
          + "".join(level(n, size, 228600 + 457200 * (n - 1), True, "mn") for n, size in enumerate((2800, 2400, 2000, 1800, 1800), 1))
          + '</p:bodyStyle><p:otherStyle/></p:txStyles></p:sldMaster>')
save("blank.pptx", "ppt/presentation.xml", {
    "ppt/presentation.xml": ("presentationml.presentation.main", f'<p:presentation {P}><p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst>'
        '<p:sldIdLst><p:sldId id="256" r:id="rId2"/></p:sldIdLst><p:sldSz cx="12192000" cy="6858000"/><p:notesSz cx="6858000" cy="9144000"/></p:presentation>'),
    "ppt/slideMasters/slideMaster1.xml": ("presentationml.slideMaster", master),
    "ppt/slideLayouts/slideLayout1.xml": layout("title", "标题幻灯片", opening),
    "ppt/slideLayouts/slideLayout2.xml": layout("obj", "标题和内容", content),
    "ppt/slideLayouts/slideLayout3.xml": layout("blank", "空白", ""),
    "ppt/slides/slide1.xml": ("presentationml.slide", f'<p:sld {P}><p:cSld><p:spTree>{TREE}' + box(2, "标题 1", 'type="ctrTitle"')
        + box(3, "副标题 2", 'type="subTitle" idx="1"') + '</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sld>'),
    "ppt/theme/theme1.xml": ("theme", theme),
    "ppt/_rels/presentation.xml.rels": (None, rels(("slideMaster", "slideMasters/slideMaster1.xml"), ("slide", "slides/slide1.xml"), ("theme", "theme/theme1.xml"))),
    "ppt/slideMasters/_rels/slideMaster1.xml.rels": (None, rels(*[("slideLayout", f"../slideLayouts/slideLayout{i}.xml") for i in (1, 2, 3)], ("theme", "../theme/theme1.xml"))),
    **{f"ppt/slideLayouts/_rels/slideLayout{i}.xml.rels": (None, rels(("slideMaster", "../slideMasters/slideMaster1.xml"))) for i in (1, 2, 3)},
    "ppt/slides/_rels/slide1.xml.rels": (None, rels(("slideLayout", "../slideLayouts/slideLayout1.xml"))),
})
