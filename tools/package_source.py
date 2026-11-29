from pathlib import Path
from zipfile import ZipFile,ZIP_DEFLATED
root=Path(__file__).resolve().parents[1]
excluded={'.git','.dart_tool','build','dist','.sites-runtime','node_modules','.wrangler'}
with ZipFile(root/'dist/source.zip','w',ZIP_DEFLATED) as z:
 for p in sorted(root.rglob('*')):
  if p.is_file() and not any(part in excluded for part in p.relative_to(root).parts) and p.name not in {'.flutter-plugins','.flutter-plugins-dependencies'}:
   z.write(p,Path('smart_horizons_academy')/p.relative_to(root))
print('Created dist/source.zip')
