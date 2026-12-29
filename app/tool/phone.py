#!/usr/bin/env python3
"""Looks at the screen of an Android phone or emulator and taps what it finds there, for the workflow.

  phone.py tap 'REGEX'         taps the first thing whose text or description is exactly that
  phone.py stop 'REGEX'        opens the shade, taps Stop in the notification with that title, unfolds it first when others
                               lie on top, and does so again until the notification is gone
  phone.py front PACKAGE       waits until the app is in front
"""
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as xml


APP = 'com.nathanieluriri.all4one'


def adb(*words):
    return subprocess.run(['adb', *words], capture_output=True, text=True)


def hold(on):
    """Lets the app stand still, or go on. The phone only tells what is on the screen when nothing moved there for a second,
    and a notification that counts moves all the time."""
    if pid := adb('shell', 'pidof', APP).stdout.split():
        for how in (['run-as', APP], ['su', '0']):
            if adb('shell', *how, 'kill', '-CONT' if not on else '-STOP', pid[0]).returncode == 0:
                return


def screen(tries=8, still=False):
    """What is on the screen now."""
    for _ in range(tries):
        if still:
            hold(True)
        try:
            adb('shell', 'rm', '-f', '/sdcard/ui.xml')
            adb('shell', 'timeout', '20', 'uiautomator', 'dump', '/sdcard/ui.xml')
            text = adb('shell', 'cat', '/sdcard/ui.xml').stdout
        finally:
            if still:
                hold(False)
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
    tapped, nodes = False, []
    for i in range(10):
        # The shade may have closed again, or never opened.
        adb('shell', 'cmd', 'statusbar', 'expand-notifications')
        time.sleep(2)
        nodes = screen(2, still=True)
        heads, stops = find(nodes, title), find(nodes, 'Stop')
        if tapped and nodes and not heads:
            return True
        y = middle(heads[0])[1] if heads else 0
        below = [n for n in stops if middle(n)[1] > y]
        arrows = find(nodes, 'Expand')
        if heads and below:
            tap(min(below, key=lambda n: middle(n)[1]))
            tapped = True
            time.sleep(5)
        elif heads and arrows:
            tap(min(arrows, key=lambda n: abs(middle(n)[1] - y)))
            time.sleep(1.5)
        elif nodes:
            # It may lie further down.
            print(f'try {i + 1}, seen: ' + ' | '.join(filter(None, (n.get('text') or n.get('content-desc') for n in nodes))))
            adb('shell', 'input', 'swipe', '540', '1500', '540', '900', '400')
            time.sleep(1)
        else:
            print(f'try {i + 1}: the phone does not tell what is on its screen')
    return tapped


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
