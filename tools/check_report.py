#!/usr/bin/env python3
"""Verify that the public report is a standalone, passive HTML document."""
import base64
import re
import struct
import sys
from html.parser import HTMLParser
from pathlib import Path


class Inspector(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.images=0
        self.tables=0
        self.h1=0

    def handle_starttag(self,tag,attrs):
        if tag in {"script","iframe","frame","object","embed","form","base","link","video","audio","source","canvas"}:
            raise ValueError(f"Unreviewed embedded component: {tag}")
        if tag=="h1": self.h1+=1
        if tag=="table": self.tables+=1
        attrs=dict(attrs)
        if any(k.startswith("on") or k in {"srcdoc","poster","srcset","background"} for k in attrs):
            raise ValueError("Unreviewed event handler or resource")
        if "href" in attrs and tag!="a": raise ValueError("Unexpected linked resource")
        if "href" in attrs and re.match(r"(?i)(?:javascript|file|data):",attrs["href"]): raise ValueError("Invalid link")
        if "src" in attrs:
            if tag!="img" or not attrs["src"].startswith("data:image/png;base64,"):
                raise ValueError("Images must be offline PNG data URIs")
            raw=base64.b64decode(attrs["src"].split(",",1)[1],validate=True)
            if raw[:8]!=b"\x89PNG\r\n\x1a\n":raise ValueError("Invalid embedded PNG")
            pos=8
            while pos<len(raw):
                length=struct.unpack(">I",raw[pos:pos+4])[0]; key=raw[pos+4:pos+8]
                if key not in (b"IHDR",b"sRGB",b"iCCP",b"pHYs",b"bKGD",b"gAMA",b"cHRM",b"PLTE",b"tRNS",b"IDAT",b"IEND"):
                    raise ValueError("Unreviewed image metadata: "+repr(key))
                pos+=12+length
            if pos!=len(raw): raise ValueError("Trailing image data")
            self.images+=1


def scrub_images(s):
    """Strip device-added EXIF, ICC, text and time metadata from inline figures.

    Copy the original essential PNG chunks including CRC; do not decode or
    change pixel samples. Then the ordinary strict verifier checks the result.
    """
    def scrub(match):
        blob=base64.b64decode(match[1],validate=True)
        if blob[:8]!=b"\x89PNG\r\n\x1a\n":raise ValueError("Invalid inline image")
        out=bytearray(blob[:8]);pos=8
        while pos<len(blob):
            length=struct.unpack(">I",blob[pos:pos+4])[0]; key=blob[pos+4:pos+8]; end=pos+12+length
            if end>len(blob): raise ValueError("Invalid chunk bounds")
            if key in (b"IHDR",b"sRGB",b"pHYs",b"bKGD",b"gAMA",b"cHRM",b"PLTE",b"tRNS",b"IDAT",b"IEND"):
                out.extend(blob[pos:end])
            elif key[:1].isupper(): raise ValueError("Unrecognized critical PNG chunk")
            pos=end
        return "data:image/png;base64,"+base64.b64encode(out).decode()
    return re.sub(r'data:image/png;base64,([A-Za-z0-9+/=]+)',scrub,s)


def check(path,mode="public"):
    s=Path(path).read_text(encoding="utf-8")
    # Check readable markup after removing base64; searching compressed image
    # bytes as text would produce false positives rather than a meaningful audit.
    normalized=re.sub(r'data:image/png;base64,[a-zA-Z0-9+/=]+',"embedded-png",s)
    personal_roots = ["/" + n + "/" for n in ("Users", "private/tmp", "home")]
    if any(n in normalized for n in personal_roots) or re.search(r"(?i)(?:\bP(?:0[1-9]|10)\b|\bfile://|url\s*\(|@import\s|ghp_[A-Za-z0-9_]{12,})",normalized):
        raise ValueError("Unexpected identifier, local path, secret, or CSS resource")
    parser=Inspector();parser.feed(s);parser.close()
    readable=" ".join(re.sub(r"<[^>]*>"," ",normalized).split()).casefold()
    markers={"public":"execution mode: public aggregate reconstruction.",
             "local":"execution mode: authorized local observation refit."}
    if markers[mode] not in readable or any(v in readable for k,v in markers.items() if k!=mode):
        raise ValueError("Missing or incorrect execution mode for this report")
    if parser.h1!=1 or parser.tables==0 or parser.images!=3: raise ValueError(f"Report structure ({parser.h1} titles; {parser.tables} tables; {parser.images} images)")
    print(f"Standalone HTML: {parser.tables} tables, {parser.images} embedded PNGs, no scripts or external render resources.")


if __name__=="__main__":
    if len(sys.argv)==4 and sys.argv[1]=="--finalize":
        source,dest=map(Path,sys.argv[2:])
        import tempfile,os
        # Verify the execution mode and all embeds *before* replacing a
        # distributed artifact; failed renders cannot clobber report.html.
        with tempfile.TemporaryDirectory(dir=dest.parent) as tmp:
            checked=Path(tmp)/"candidate.html"
            checked.write_text(scrub_images(source.read_text(encoding="utf-8")),encoding="utf-8")
            check(checked)
            os.replace(checked,dest)
    else:
        check(sys.argv[1] if len(sys.argv)>1 else "report.html")
