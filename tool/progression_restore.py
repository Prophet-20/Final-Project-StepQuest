"""Run on a fresh disposable Android emulator and a local demo-stepquest Firebase suite."""
import json
import os
import re
import subprocess
import sys
import time
import urllib.request
import xml.etree.ElementTree as ET

SERIAL = None
ADB = os.environ.get('ADB', 'adb')
PACKAGE = 'com.example.stepquest'
BASE = 'http://127.0.0.1:8080/v1/projects/demo-stepquest/databases/(default)/documents'


def adb(*args):
    return subprocess.check_output([ADB, '-s', SERIAL, *args], text=True).strip()


def wait_node(label, timeout=45):
    deadline = time.monotonic() + timeout
    labels = []
    while time.monotonic() < deadline:
        result = adb('shell', 'uiautomator', 'dump', '/sdcard/stepquest-test.xml')
        if 'dumped' not in result:
            time.sleep(0.25)
            continue
        data = adb('shell', 'cat', '/sdcard/stepquest-test.xml')
        nodes = ET.fromstring(data).iter('node')
        labels = []
        for node in nodes:
            value = node.get('content-desc') or node.get('text') or ''
            labels.append(value)
            if label in value:
                return node
        time.sleep(0.25)
    raise AssertionError(f'Missing {label!r} in {list(filter(None, labels))}')


def tap(label):
    node = wait_node(label)
    x1, y1, x2, y2 = map(int, re.findall(r'\d+', node.get('bounds')))
    adb('shell', 'input', 'tap', str((x1+x2)//2), str((y1+y2)//2))


def open_progression():
    adb('shell', 'am', 'start', '-n', PACKAGE + '/.MainActivity')
    tap('Continue adventure')
    tap('Quest')
    tap('Open daily quest')


def api(url, fields=None):
    data = None if fields is None else json.dumps({'fields': fields}).encode()
    req = urllib.request.Request(url, data=data, method='GET' if data is None else 'PATCH',
                                 headers={'Authorization':'Bearer owner', 'Content-Type':'application/json'})
    with urllib.request.urlopen(req, timeout=10) as response:
        return json.load(response)


def verify_screen(source):
    wait_node(source)
    for label in ['109 XP', 'Level 2 · Attack 2', 'Runes: 1', 'Receipt: reward_restore']:
        wait_node(label)


def main():
    global SERIAL
    if len(sys.argv) != 2 or not re.fullmatch(r'emulator-\d+', sys.argv[1]):
        raise SystemExit('Supply a disposable Android emulator serial')
    SERIAL = sys.argv[1]
    for port in ['8080', '9099']:
        adb('reverse', 'tcp:'+port, 'tcp:'+port)
    adb('shell', 'am', 'force-stop', PACKAGE)
    open_progression()
    wait_node('Server confirmed')
    accounts = api('http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/projects/demo-stepquest/accounts:batchGet')['users']
    if len(accounts) != 1:
        raise RuntimeError('Use a fresh Auth emulator with a single synthetic player')
    user = BASE + '/users/' + accounts[0]['localId']
    # Create-only seed prevents resetting existing progression.
    api(user + '?currentDocument.exists=false',
        {'xp': {'integerValue':'99'}, 'energy': {'integerValue':'500'}})
    wait_node('99 XP')
    api(user + '/rewardRequests/restore?currentDocument.exists=false', {'kind': {'stringValue':'gatekeeper'}})
    verify_screen('Server confirmed')
    adb('shell', 'am', 'force-stop', PACKAGE)
    adb('reverse', '--remove', 'tcp:8080')
    try:
        open_progression()
        verify_screen('Cached')
    finally:
        adb('reverse', 'tcp:8080', 'tcp:8080')
    verify_screen('Server confirmed')
    state = api(user)['fields']
    assert [int(state[k]['integerValue']) for k in ('xp','level','attack','energy')] == [109,2,2,0]
    assert int(api(user+'/inventory/rune')['fields']['count']['integerValue']) == 1
    assert api(user+'/receipts/reward_restore')['fields']['status']['stringValue'] == 'awarded'
    print('ProgressionRestore passed: 109 XP, level 2, attack 2, one rune and the same receipt online, after offline cold start, and after reconnect.')


if __name__ == '__main__':
    main()
