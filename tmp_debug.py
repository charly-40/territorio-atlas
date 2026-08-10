import pathlib, os
root = pathlib.Path(r'c:/tracker_osm')
all_files = [p.resolve() for p in root.rglob('*.dart') if 'build' not in p.parts and '.dart_tool' not in p.parts and 'generated' not in p.parts]
print('main exists', (root/'lib'/'main.dart').resolve() in all_files)
print('app exists', (root/'lib'/'app'/'app.dart').resolve() in all_files)

files = {os.path.normcase(str(p)): p for p in all_files}
main = (root/'lib'/'main.dart').resolve()
print('main key', os.path.normcase(str(main)) in files)
print('app key', os.path.normcase(str((root/'lib'/'app'/'app.dart').resolve())) in files)

with open(main, encoding='utf-8', errors='ignore') as f:
    lines = [line.strip() for line in f.readlines() if line.strip().startswith('import ')]
print('main imports', lines)
from_file = main
imp = "app/app.dart"
path = (pathlib.Path(str(from_file)).parent / imp).resolve()
print('resolved app', path)
print('resolved app key', os.path.normcase(str(path)) in files)
print('normalized path exists in files', os.path.normcase(str(path)))
print('files count', len(files))
for k in files:
    if 'app\app.dart'.lower() in k.lower():
        print('found key', k)
