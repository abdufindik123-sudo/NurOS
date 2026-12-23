#!/bin/bash
# NurOS ISO oluşturucu (Debian 13 tabanlı, 64 bit)
set -e
[ "$EUID" -eq 0 ] || { echo "sudo ile çalıştırın"; exit 1; }
apt-get update
apt-get install -y live-build python3-pil fonts-dejavu-core
rm -rf nuros && mkdir -p nuros && cd nuros

lb config --distribution trixie --architectures amd64 \
  --archive-areas "main contrib non-free-firmware" \
  --debian-installer none \
  --iso-application NurOS --iso-publisher NurOS --iso-volume NurOS \
  --chroot-squashfs-compression-type zstd \
  --bootappend-live "boot=live components quiet splash hostname=nuros locales=tr_TR.UTF-8 keyboard-layouts=tr timezone=Europe/Istanbul"

mkdir -p config/package-lists config/hooks/normal
I=config/includes.chroot
mkdir -p $I/usr/local/bin $I/usr/share/applications $I/etc/xdg/autostart \
  $I/usr/share/nuros $I/etc/sddm.conf.d $I/etc/default $I/etc/skel/.config \
  $I/usr/share/sddm/themes/breeze

cat > config/package-lists/nuros.list.chroot <<'P'
kde-plasma-desktop
plasma-nm
plasma-pa
network-manager
sddm
python3-pyqt6
python3-pyqt6.qtwebengine
python3-pil
fonts-dejavu-core
libglib2.0-bin
locales
locales-all
fonts-noto-core
fonts-noto-cjk
fonts-noto-color-emoji
firmware-linux
firmware-iwlwifi
firmware-realtek
curl
ca-certificates
sudo
calamares
calamares-settings-debian
grub-efi-amd64
grub-pc-bin
shim-signed
efibootmgr
plymouth
plymouth-themes
zram-tools
earlyoom
P

# ---------- Logo ve resim üretici (hem ISO hem sistem içinde kullanılır) ----------
cat > $I/usr/share/nuros/gfx.py <<'G'
from PIL import Image, ImageDraw, ImageFont
F = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
SVG = ('<svg xmlns="http://www.w3.org/2000/svg" width="640" height="480" viewBox="0 0 640 480">'
       '<defs><linearGradient id="g" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#0c1440"/>'
       '<stop offset="1" stop-color="#1e3a8a"/></linearGradient></defs>'
       '<rect width="640" height="480" fill="url(#g)"/><circle cx="320" cy="210" r="70" fill="#ffbe28"/>'
       '<text x="320" y="240" font-size="90" font-family="DejaVu Sans" font-weight="bold" '
       'text-anchor="middle" fill="#0f1946">N</text>'
       '<text x="320" y="340" font-size="48" font-family="DejaVu Sans" font-weight="bold" '
       'text-anchor="middle" fill="#ffffff">NurOS</text></svg>')

def _logo(dr, cx, cy, r):
    dr.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(255, 190, 40))
    dr.text((cx, cy), "N", font=ImageFont.truetype(F, max(8, int(r * 1.3))), fill=(15, 25, 70), anchor="mm")

def wallpaper(w, h):
    img = Image.new("RGB", (w, h))
    d = ImageDraw.Draw(img)
    for y in range(h):
        t = y / h
        d.line([(0, y), (w, y)], fill=(int(12 + 20 * t), int(20 + 40 * t), int(60 + 90 * t)))
    r = max(10, int(min(w, h) * 0.13))
    _logo(d, w // 2, h // 2 - int(r * 0.3), r)
    d.text((w // 2, h // 2 + int(r * 1.5)), "NurOS", font=ImageFont.truetype(F, max(8, int(r * 0.7))),
           fill="white", anchor="mm")
    return img

def icon(size=256):
    im = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    _logo(ImageDraw.Draw(im), size // 2, size // 2, int(size * 0.47))
    return im

def fit_icon(w, h):
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    s = min(w, h)
    im.paste(icon(s), ((w - s) // 2, (h - s) // 2))
    return im
G

python3 - $I/usr/share/nuros <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import gfx
gfx.wallpaper(1920, 1080).save(sys.argv[1] + "/duvar.png")
gfx.icon(256).save(sys.argv[1] + "/logo.png")
PY

# ---------- Açılış menüsü (boot) yazıları ve resmi ----------
mkdir -p config/bootloaders
cp -a /usr/share/live/build/bootloaders/. config/bootloaders/
python3 - $I/usr/share/nuros <<'PY'
import os, sys
sys.path.insert(0, sys.argv[1])
import gfx
from PIL import Image
for root, _, files in os.walk("config/bootloaders"):
    for n in files:
        p = os.path.join(root, n)
        if os.path.islink(p):
            continue
        l = n.lower()
        if l.endswith(".png") and "splash" in l:
            w, h = Image.open(p).size
            gfx.wallpaper(w, h).save(p)
        elif l.endswith(".svg"):
            open(p, "w").write(gfx.SVG)
        else:
            try:
                t = open(p, encoding="utf-8").read()
            except Exception:
                continue
            t2 = t.replace("Debian GNU/Linux", "NurOS").replace("Debian", "NurOS")
            if t2 != t:
                open(p, "w", encoding="utf-8").write(t2)
PY

# ---------- Hafiflik ayarları ----------
cat > $I/etc/default/zramswap <<'E'
ALGO=zstd
PERCENT=60
E
cat > $I/etc/skel/.config/kdeglobals <<'E'
[KDE]
AnimationDurationFactor=0
E
cat > $I/etc/skel/.config/baloofilerc <<'E'
[Basic Settings]
Indexing-Enabled=false
E
cat > $I/etc/skel/.config/kwinrc <<'E'
[Plugins]
blurEnabled=false
contrastEnabled=false
E
cat > $I/etc/skel/.config/kscreenlockerrc <<'E'
[Daemon]
Autolock=false
LockOnResume=false
E

# ---------- Giriş ekranı ----------
cat > $I/etc/sddm.conf.d/nuros.conf <<'E'
[General]
DisplayServer=wayland

[Theme]
Current=breeze
E
cat > $I/usr/share/sddm/themes/breeze/theme.conf.user <<'E'
[General]
type=image
background=/usr/share/nuros/duvar.png
E

# ---------- Kurulu sistemde GRUB adı ve açılış ekranı ----------
mkdir -p $I/etc/default/grub.d
cat > $I/etc/default/grub.d/nuros.cfg <<'E'
GRUB_DISTRIBUTOR="NurOS"
GRUB_CMDLINE_LINUX_DEFAULT="quiet splash"
E

# ---------- Android + kimlik + kurulum ekranı + açılış animasyonu ----------
cat > config/hooks/normal/9000-nuros.hook.chroot <<'H'
#!/bin/sh
set -e

# Android (Waydroid)
curl -s https://repo.waydro.id | bash -s trixie
apt-get update
apt-get install -y waydroid

# Sistem kimliği
cat > /usr/lib/os-release <<'E'
PRETTY_NAME="NurOS"
NAME="NurOS"
VERSION_ID="1"
VERSION="1.0"
ID=nuros
ID_LIKE=debian
HOME_URL="https://github.com/abdufindik123-sudo/NurOS"
E
printf 'NurOS \\n \\l\n\n' > /etc/issue
printf 'NurOS\n' > /etc/issue.net
: > /etc/motd

# Calamares kurulum ekranını NurOS yap
B=""
for d in /etc/calamares/branding/debian /usr/share/calamares/branding/debian; do
  [ -d "$d" ] && B="$d" && break
done
if [ -n "$B" ]; then
  D="$(dirname "$B")/nuros"
  rm -rf "$D"; cp -a "$B" "$D"
  find "$D" -type f \( -name '*.desc' -o -name '*.qml' -o -name '*.conf' -o -name '*.html' -o -name '*.svg' \) \
    -exec sed -i 's/Debian GNU\/Linux/NurOS/g; s/Debian/NurOS/g; s#https\?://[A-Za-z.]*debian\.org[^ "<]*#https://github.com/abdufindik123-sudo/NurOS#g' {} +
  python3 - "$D" <<'PY'
import os, sys
sys.path.insert(0, "/usr/share/nuros")
import gfx
from PIL import Image
for root, _, files in os.walk(sys.argv[1]):
    for n in files:
        p = os.path.join(root, n)
        if os.path.islink(p):
            continue
        l = n.lower()
        if l.endswith((".png", ".jpg", ".jpeg")):
            try:
                w, h = Image.open(p).size
            except Exception:
                continue
            if any(k in l for k in ("welcome", "slide", "bg", "back", "wall")):
                im = gfx.wallpaper(w, h)
            else:
                im = gfx.fit_icon(w, h)
            if l.endswith((".jpg", ".jpeg")):
                im = im.convert("RGB")
            im.save(p)
        elif l.endswith(".svg"):
            open(p, "w").write(gfx.SVG)
PY
  if [ -f /etc/calamares/settings.conf ]; then
    sed -i 's/^branding:.*/branding: nuros/' /etc/calamares/settings.conf
  fi
fi

# Kurulum kısayolu (Debian'lı olanı kaldır)
rm -f /usr/share/applications/install-debian.desktop
cat > /usr/share/applications/nur-kur.desktop <<'E'
[Desktop Entry]
Type=Application
Name=NurOS'u Kur
Name[en]=Install NurOS
Exec=sh -c "if [ -x /usr/bin/calamares_polkit ]; then calamares_polkit; else sudo -E calamares; fi"
Icon=/usr/share/nuros/logo.png
Terminal=false
Categories=System;
E
mkdir -p /etc/skel/Desktop
rm -f /etc/skel/Desktop/install-debian.desktop
cp /usr/share/applications/nur-kur.desktop /etc/skel/Desktop/
chmod +x /etc/skel/Desktop/nur-kur.desktop

# Açılış animasyonu (logo)
T=/usr/share/plymouth/themes/nuros
mkdir -p $T
cp /usr/share/nuros/logo.png $T/logo.png
cat > $T/nuros.plymouth <<'E'
[Plymouth Theme]
Name=NurOS
Description=NurOS
ModuleName=script

[script]
ImageDir=/usr/share/plymouth/themes/nuros
ScriptFile=/usr/share/plymouth/themes/nuros/nuros.script
E
cat > $T/nuros.script <<'E'
Window.SetBackgroundTopColor(0.05, 0.08, 0.25);
Window.SetBackgroundBottomColor(0.12, 0.22, 0.55);
img = Image("logo.png");
spr = Sprite(img);
spr.SetX(Window.GetWidth() / 2 - img.GetWidth() / 2);
spr.SetY(Window.GetHeight() / 2 - img.GetHeight() / 2);
E
plymouth-set-default-theme nuros || true
update-initramfs -u || true
H
chmod +x config/hooks/normal/9000-nuros.hook.chroot

# ---------- Tarayıcı ----------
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

cat > $I/usr/share/applications/nur-android-kur.desktop <<'D'
[Desktop Entry]
Type=Application
Name=Android'i Kur (ilk kez)
Exec=sh -c "sudo waydroid init; sudo systemctl enable --now waydroid-container; echo; echo Bitti. Simdi Waydroid'i acabilirsin.; read x"
Terminal=true
Icon=/usr/share/nuros/logo.png
Categories=System;
D

# ---------- Panel yukarı + Başlat düğmesi logosu + duvar kağıdı ----------
cat > $I/usr/local/bin/nur-panel <<'S'
#!/bin/sh
F="$HOME/.config/nur-panel-tamam"
[ -e "$F" ] && exit 0
for i in 1 2 3 4 5 6 7 8 9 10; do
  sleep 3
  gdbus call --session --dest org.kde.plasmashell --object-path /PlasmaShell \
    --method org.kde.PlasmaShell.evaluateScript \
    'panels().forEach(function(p){p.location="top"; p.height=40; p.widgets().forEach(function(w){if(w.type=="org.kde.plasma.kickoff"||w.type=="org.kde.plasma.kicker"||w.type=="org.kde.plasma.kickerdash"){w.currentConfigGroup=["General"]; w.writeConfig("icon","/usr/share/nuros/logo.png"); w.reloadConfig();}});});' \
    >/dev/null 2>&1 && break
done
plasma-apply-wallpaperimage /usr/share/nuros/duvar.png
touch "$F"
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
