#!/bin/bash
# NurOS ISO oluşturucu. Debian 13 (64 bit) üzerinde: sudo bash nuros-olustur.sh
set -e
[ "$EUID" -eq 0 ] || { echo "sudo ile çalıştırın"; exit 1; }
apt-get update
apt-get install -y live-build
mkdir -p nuros && cd nuros

lb config --distribution trixie --architectures amd64 \
  --archive-areas "main contrib non-free-firmware" \
  --debian-installer live --iso-volume NurOS \
  --bootappend-live "boot=live components locales=tr_TR.UTF-8 keyboard-layouts=tr timezone=Europe/Istanbul"

mkdir -p config/package-lists config/hooks/normal
I=config/includes.chroot
mkdir -p $I/usr/local/bin $I/usr/share/applications $I/etc/xdg/autostart

cat > config/package-lists/nuros.list.chroot <<'P'
kde-plasma-desktop
plasma-nm
plasma-pa
sddm
python3-pyqt6
python3-pyqt6.qtwebengine
libglib2.0-bin
locales
firmware-linux
firmware-iwlwifi
firmware-realtek
curl
ca-certificates
P

# Sistem adı
cat > config/hooks/normal/9000-nuros.hook.chroot <<'H'
#!/bin/sh
set -e
sed -i 's/^PRETTY_NAME=.*/PRETTY_NAME="NurOS"/' /usr/lib/os-release
H
chmod +x config/hooks/normal/9000-nuros.hook.chroot

# Hafif tarayıcı
cat > $I/usr/local/bin/nur-tarayici <<'B'
#!/usr/bin/python3
import sys
from PyQt6.QtCore import QUrl
from PyQt6.QtGui import QKeySequence, QShortcut
from PyQt6.QtWidgets import QApplication, QMainWindow, QTabWidget, QToolBar, QLineEdit
from PyQt6.QtWebEngineWidgets import QWebEngineView

HOME = "https://duckduckgo.com"

class Sayfa(QWebEngineView):
    def __init__(self, pencere):
        super().__init__()
        self.pencere = pencere
    def createWindow(self, tur):
        return self.pencere.yeni("about:blank")

class Tarayici(QMainWindow):
    def __init__(self, adres):
        super().__init__()
        self.setWindowTitle("Nur Tarayıcı")
        self.resize(1100, 700)
        self.sekmeler = QTabWidget(tabsClosable=True, documentMode=True)
        self.sekmeler.tabCloseRequested.connect(self.kapat)
        self.sekmeler.currentChanged.connect(self.degisti)
        self.setCentralWidget(self.sekmeler)
        bar = QToolBar(movable=False)
        self.addToolBar(bar)
        bar.addAction("←", lambda: self.sayfa().back())
        bar.addAction("→", lambda: self.sayfa().forward())
        bar.addAction("⟳", lambda: self.sayfa().reload())
        self.adres = QLineEdit(placeholderText="Ara veya adres yaz")
        self.adres.returnPressed.connect(self.git)
        bar.addWidget(self.adres)
        bar.addAction("+", lambda: self.yeni(HOME))
        QShortcut(QKeySequence("Ctrl+T"), self, lambda: self.yeni(HOME))
        QShortcut(QKeySequence("Ctrl+W"), self, lambda: self.kapat(self.sekmeler.currentIndex()))
        self.yeni(adres)

    def sayfa(self):
        return self.sekmeler.currentWidget()

    def yeni(self, adres):
        s = Sayfa(self)
        i = self.sekmeler.addTab(s, "Yeni sekme")
        s.titleChanged.connect(lambda t: self.sekmeler.setTabText(self.sekmeler.indexOf(s), t[:24]))
        s.urlChanged.connect(lambda u: s is self.sayfa() and self.adres.setText(u.toString()))
        s.setUrl(QUrl(adres))
        self.sekmeler.setCurrentIndex(i)
        return s

    def degisti(self, i):
        if self.sayfa():
            self.adres.setText(self.sayfa().url().toString())

    def kapat(self, i):
        if self.sekmeler.count() == 1:
            self.close()
            return
        s = self.sekmeler.widget(i)
        self.sekmeler.removeTab(i)
        s.deleteLater()

    def git(self):
        t = self.adres.text().strip()
        if " " in t or "." not in t:
            u = QUrl("https://duckduckgo.com/")
            u.setQuery("q=" + bytes(QUrl.toPercentEncoding(t)).decode())
        else:
            u = QUrl.fromUserInput(t)
        self.sayfa().setUrl(u)

app = QApplication(sys.argv)
w = Tarayici(sys.argv[1] if len(sys.argv) > 1 else HOME)
w.show()
sys.exit(app.exec())
B
chmod +x $I/usr/local/bin/nur-tarayici

cat > $I/usr/share/applications/nur-tarayici.desktop <<'D'
[Desktop Entry]
Type=Application
Name=Tarayıcı
Exec=nur-tarayici %u
Icon=internet-web-browser
Categories=Network;WebBrowser;
MimeType=x-scheme-handler/http;x-scheme-handler/https;text/html;
D

# Paneli ilk açılışta yukarı taşı
cat > $I/usr/local/bin/nur-panel <<'S'
#!/bin/sh
F="$HOME/.config/nur-panel-tamam"
[ -e "$F" ] && exit 0
sleep 8
gdbus call --session --dest org.kde.plasmashell --object-path /PlasmaShell \
  --method org.kde.PlasmaShell.evaluateScript \
  'panels().forEach(function(p){p.location="top"; p.height=40});' && touch "$F"
S
chmod +x $I/usr/local/bin/nur-panel

cat > $I/etc/xdg/autostart/nur-panel.desktop <<'D'
[Desktop Entry]
Type=Application
Name=Panel ayarı
Exec=nur-panel
OnlyShowIn=KDE;
D

lb build
echo "Hazır: $(pwd)/live-image-amd64.hybrid.iso"
