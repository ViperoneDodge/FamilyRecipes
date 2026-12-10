import pathlib
import re

root = pathlib.Path('windows')

cm = root / 'CMakeLists.txt'
# Finestra larga quanto la pagina (NotebookPage.maxPageWidth = 860 + margini), nome e icona dell'app.
s = cm.read_text()
if '_SILENCE_EXPERIMENTAL_COROUTINE' not in s:
    s = re.sub(r'^project\(', 'add_compile_definitions(_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS)\nproject(', s, count=1, flags=re.M)
s = s.replace('/W4 /WX', '/W4')
cm.write_text(s)

main = root / 'runner' / 'main.cpp'
s = main.read_text()
s = s.replace('Win32Window::Point origin(10, 10);', 'Win32Window::Point origin(40, 20);')
s = s.replace('Win32Window::Size size(1280, 720);', 'Win32Window::Size size(960, 820);')
s = s.replace('window.Create(L"familyrecipes"', 'window.Create(L"FamilyRecipes"')
main.write_text(s)

win = root / 'runner' / 'win32_window.cpp'
s = win.read_text()
limits = """  switch (message) {
    case WM_GETMINMAXINFO: {
      const double k = GetDpiForWindow(hwnd) / 96.0;
      const LONG frame = static_cast<LONG>(16 * k);
      const LONG maxW = static_cast<LONG>(960 * k) + frame;
      auto info = reinterpret_cast<MINMAXINFO*>(lparam);
      info->ptMinTrackSize.x = static_cast<LONG>(600 * k);
      info->ptMinTrackSize.y = static_cast<LONG>(560 * k);
      info->ptMaxTrackSize.x = maxW;
      MONITORINFO mi = {sizeof(mi)};
      if (GetMonitorInfo(MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST), &mi)) {
        const LONG workW = mi.rcWork.right - mi.rcWork.left;
        const LONG workH = mi.rcWork.bottom - mi.rcWork.top;
        const LONG w = workW < maxW ? workW : maxW;
        info->ptMaxSize.x = w;
        info->ptMaxSize.y = workH;
        info->ptMaxPosition.x = mi.rcWork.left - mi.rcMonitor.left + (workW - w) / 2;
        info->ptMaxPosition.y = mi.rcWork.top - mi.rcMonitor.top;
      }
      return 0;
    }
"""
if 'WM_GETMINMAXINFO' not in s:
    assert s.count('  switch (message) {\n') == 1
    s = s.replace('  switch (message) {\n', limits, 1)
win.write_text(s)

from PIL import Image
img = Image.open('assets/icon.png').convert('RGBA')
img.save(root / 'runner' / 'resources' / 'app_icon.ico', sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])

rc = root / 'runner' / 'Runner.rc'
s = rc.read_text()
s = s.replace('VALUE "ProductName", "familyrecipes"', 'VALUE "ProductName", "FamilyRecipes"')
s = s.replace('VALUE "FileDescription", "familyrecipes"', 'VALUE "FileDescription", "FamilyRecipes"')
rc.write_text(s)
print('patch windows ok')
