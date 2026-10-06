#!/usr/bin/env python3
"""Static write-boundary checks; real cross-app cancellation is separately required."""
from pathlib import Path
import re
source=(Path(__file__).resolve().parents[1]/'Sources/VoiceInput/CrossApplicationTextInputClient.swift').read_text()
def method(name):
    start=source.index('func '+name+'(')
    # These methods have default closure parameters, so begin at the return type.
    signature=re.search(r'\)\s*->\s*[A-Za-z_][A-Za-z_0-9?]*\s*\{',source[start:])
    assert signature, name
    body=start+signature.end()-1
    depth=1; end=body+1
    while depth:
        depth+=(source[end]=='{')-(source[end]=='}'); end+=1
    return source[body:end]
insertion=method('insert')
assert insertion.index('activateAndConfirmTargetApplication(')<insertion.index('copyToClipboard(')
assert 'guard isStillValid()' in insertion[insertion.index('activateAndConfirmTargetApplication('):insertion.index('copyToClipboard(')]
for name,boundary in [('copyToClipboard','pasteboard.clearContents()'),('insertUsingAccessibility','AXUIElementSetAttributeValue('),('postUnicodeText','keyDown.post('),('postCommandPaste','keyDown.post(')]:
    body=method(name)
    assert 'isStillValid()' in body[:body.index(boundary)], name
    if name.startswith('post'):
        assert 'isConfirmedFrontmostTarget(expectedTargetPID), isStillValid()' in body[:body.index(boundary)], name
assert 'guard isStillValid() else { return false }' in method('waitForTargetActivation')
print('STATIC-INPUT-CANCEL passed: clipboard follows activation; every write path rechecks session validity. Does not prove real UI cancellation.')
