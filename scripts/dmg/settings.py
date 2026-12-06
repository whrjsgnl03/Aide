# dmgbuild 설정 (scripts/make-dmg.sh 가 -D app=… -D bg=… 로 부른다). Finder 를 조작하지 않고 창 배치를 파일로 쓴다.
import os.path
app = defines["app"]
format = "UDZO"
files = [app]
symlinks = {"Applications": "/Applications"}
background = defines["bg"]
icon = defines["icon"]                      # 열었을 때 디스크 아이콘
window_rect = ((200, 140), (660, 420))      # background.py 의 W, H 와 같게
icon_size = 128
text_size = 13
icon_locations = {os.path.basename(app): (175, 200), "Applications": (485, 200)}   # background.py 의 아이콘 자리
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
default_view = "icon-view"
show_icon_preview = False
arrange_by = None
