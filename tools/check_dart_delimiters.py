#!/usr/bin/env python3
"""Supplementary lexical check; not a Dart parser or substitute for flutter analyze.
Handles delimiters, nested block comments, raw/triple strings and ${...} expressions.
"""
import argparse
from pathlib import Path

class LexicalError(ValueError):
    pass

def check(source):
    pos=0
    n=len(source)
    def fail(message, index):
        line=source.count('\n',0,index)+1
        col=index-source.rfind('\n',0,index)
        raise LexicalError(f'{line}:{col}: {message}')
    def code(end=None, start=0):
        nonlocal pos
        stack=[]
        while pos<n:
            c=source[pos]
            if source.startswith('//',pos):
                i=source.find('\n',pos);pos=n if i<0 else i;continue
            if source.startswith('/*',pos):
                at=pos;pos+=2;depth=1
                while pos<n and depth:
                    if source.startswith('/*',pos):depth+=1;pos+=2
                    elif source.startswith('*/',pos):depth-=1;pos+=2
                    else:pos+=1
                if depth:fail('unclosed block comment',at)
                continue
            raw=c in 'rR' and pos+1<n and source[pos+1] in "'\"" and (pos==0 or not (source[pos-1].isalnum() or source[pos-1] in '_$'))
            if raw or c in "'\"":
                if raw:pos+=1
                string(raw);continue
            if c in '([{':stack.append((c,pos))
            elif c in ')]}':
                if not stack:
                    if c==end:pos+=1;return
                    fail(f'unexpected {c}',pos)
                op,at=stack.pop()
                if '([{'.index(op)!=')]}'.index(c):fail(f'{op} opened at offset {at} closed by {c}',pos)
            pos+=1
        if stack:fail(f'unclosed {stack[-1][0]}',stack[-1][1])
        if end:fail(f'unclosed interpolation; expected {end}',start)
    def string(raw):
        nonlocal pos
        at=pos;q=source[pos];delimiter=q*3 if source.startswith(q*3,pos) else q;pos+=len(delimiter)
        while pos<n:
            if source.startswith(delimiter,pos):pos+=len(delimiter);return
            c=source[pos]
            if c in '\r\n' and len(delimiter)==1:fail('newline in single-line string',pos)
            if not raw and c=='\\':pos+=2;continue
            if not raw and source.startswith('${',pos):i=pos;pos+=2;code('}',i);continue
            pos+=1
        fail('unclosed string',at)
    code()

def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--root',type=Path,default=Path(__file__).resolve().parent.parent);args=ap.parse_args()
    paths=sorted(p for d in ('lib','test','integration_test') for p in (args.root/d).rglob('*.dart'))
    failures=0
    for p in paths:
        try:check(p.read_text(encoding='utf-8'))
        except (LexicalError,UnicodeError) as e:print(f'{p.relative_to(args.root)}:{e}');failures+=1
    print(f'Dart lexical delimiter check: {len(paths)} files, {failures} failures (not Flutter analysis)')
    return int(failures>0)
if __name__=='__main__':raise SystemExit(main())
