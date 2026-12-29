#!/usr/bin/env python3
"""Looks at the screen of an Android phone or emulator and taps what it finds there, for the workflow.

  phone.py tap 'REGEX'         taps the first thing whose text or description is exactly that
  phone.py stop 'REGEX'        taps Stop in the notification with that title, and unfolds it first when others lie on top
  phone.py front PACKAGE       waits until the app is in front
"""
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as xml


def adb(*words):
    return subprocess.run(['adb', *words], capture_output=True, text=True)


def screen():
    """What is on the screen now. A bar that moves can keep the phone from answering, so it is asked again."""
    for _ in range(8):
        adb('shell', 'rm', '-f', '/sdcard/ui.xml')
        adb('shell', 'uiautomator', 'dump', '/sdcard/ui.xml')
        text = adb('shell', 'cat', '/sdcard/ui.xml').stdout
        if '<hierarchy' in text:
            return list(xml.fromstring(text[text.index('<hierarchy'):text.rindex('>') + 1]).iter('node'))
        time.sleep(.7)
    return []


def middle(node):
    a, b, c, d = map(int, re.findall(r'-?\d+', node.get('bounds')))
    return (a + c) // 2, (b + d) // 2


def find(nodes, what):
    return [n for n in nodes if any(re.fullmatch(what, n.get(k) or '') for k in ('text', 'content-desc'))]


def tap(node):
    x, y = middle(node)
    print(f"tap {node.get('text') or node.get('content-desc')} at {x},{y}")
    adb('shell', 'input', 'tap', str(x), str(y))


def stop(title):
    for _ in range(6):
        nodes = screen()
        heads, stops = find(nodes, title), find(nodes, 'Stop')
        if heads and stops:
            y = middle(heads[0])[1]
            below = [n for n in stops if middle(n)[1] > y]
            if below:
                tap(min(below, key=lambda n: middle(n)[1]))
                return True
        arrows = find(nodes, 'Expand')
        if heads and arrows:
            y = middle(heads[0])[1]
            tap(min(arrows, key=lambda n: abs(middle(n)[1] - y)))
        time.sleep(1.5)
    print('seen: ' + ' | '.join(filter(None, (n.get('text') or n.get('content-desc') for n in nodes))))
    return False


def front(package):
    for _ in range(40):
        if re.search(rf'(topResumedActivity|mResumedActivity).*{re.escape(package)}/', adb('shell', 'dumpsys', 'activity', 'activities').stdout):
            return True
        time.sleep(.5)
    return False


def main():
    what, name = sys.argv[1:]
    if what == 'tap':
        for _ in range(4):
            if hit := find(screen(), name):
                return tap(hit[0])
            time.sleep(1)
        sys.exit(f'There is no {name} on the screen')
    if not {'stop': stop, 'front': front}[what](name):
        sys.exit(f'{what} {name}: no')


if __name__ == '__main__':
    main()
