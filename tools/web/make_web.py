"""Puts GMSentry.js back into GMSentry.yy (extgen's output has no HTML5), and checks that it has every function of spec.gmidl."""
import pathlib
import re

EXT = pathlib.Path(__file__).resolve().parents[2] / 'source/GMSentry_gml/extensions/GMSentry'
js = (EXT / 'GMSentry.js').read_text(encoding='utf-8')
for name in re.findall(r'^function (\w+)\(', (EXT / 'source/spec.gmidl').read_text(encoding='utf-8'), re.M):
    assert f'function __EXT_NATIVE__{name}(' in js, f'{name} is missing in GMSentry.js'
path = EXT / 'GMSentry.yy'
text = path.read_text(encoding='utf-8')
if '"GMSentry.js"' not in text:
    entry = '''
        {
          "$GMProxyFile": "",
          "%Name": "GMSentry.js",
          "name": "GMSentry.js",
          "resourceType": "GMProxyFile",
          "resourceVersion": "2.0",
          "TargetMask": 5
        },'''
    assert '"ProxyFiles": [' in text
    path.write_text(text.replace('"ProxyFiles": [', '"ProxyFiles": [' + entry, 1), encoding='utf-8', newline='\n')
    print('GMSentry.js added to GMSentry.yy')
