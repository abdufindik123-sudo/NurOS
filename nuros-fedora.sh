#!/bin/bash
# NurOS (Fedora tabanlı) ISO oluşturucu — Fedora konteyneri içinde çalışır
set -e
cd "$(dirname "$0")"; TOP="$PWD"

dnf -y install kiwi kiwi-systemdeps distribution-gpg-keys git python3-pillow dejavu-sans-fonts which
SURUM=$(. /etc/os-release; echo "$VERSION_ID")
echo "Fedora sürümü: $SURUM"

rm -rf nuros-fedora && mkdir -p nuros-fedora && cd nuros-fedora
W="$PWD"
git clone https://pagure.io/fedora-kiwi-descriptions.git desc \
  || git clone https://forge.fedoraproject.org/releng/kiwi-descriptions.git desc
cd desc
git checkout "f$SURUM" 2>/dev/null || echo "f$SURUM dalı yok, ana dal kullanılıyor"

R=root
mkdir -p $R/usr/share/nuros $R/usr/local/bin $R/usr/share/applications $R/etc/xdg/autostart

cat > $W/gfx.py <<'NURDOSYA_gfx_py'
import math, random, json, os, sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageChops

def _font(size):
    for p in ("/usr/share/fonts/dejavu-sans-fonts/DejaVuSans-Bold.ttf",
              "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
              "/usr/share/fonts/dejavu/DejaVuSans-Bold.ttf"):
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()

# id, ad, aksan, koyu mu, logo biçimi, [arka plan renkleri], [ışık lekeleri]
TEMALAR = [
    dict(id="aurora",  ad="Aurora",      aksan="#8b6cff", koyu=True,  logo="halka",
         taban=(8, 10, 28),  leke=[(110, 70, 255), (0, 200, 170), (255, 80, 190)]),
    dict(id="okyanus", ad="Okyanus",     aksan="#27b6ff", koyu=True,  logo="kare",
         taban=(4, 14, 34),  leke=[(0, 120, 255), (0, 220, 220), (70, 60, 220)]),
    dict(id="gunbati", ad="Gün Batımı",  aksan="#ff7a45", koyu=True,  logo="yildiz",
         taban=(26, 8, 22),  leke=[(255, 110, 40), (255, 50, 120), (150, 40, 220)]),
    dict(id="gece",    ad="Gece",        aksan="#b388ff", koyu=True,  logo="damla",
         taban=(6, 6, 12),   leke=[(90, 50, 200), (30, 30, 90), (160, 60, 160)]),
    dict(id="sabah",   ad="Sabah",       aksan="#2f7bff", koyu=False, logo="halka",
         taban=(232, 238, 250), leke=[(150, 190, 255), (255, 190, 220), (190, 240, 225)]),
]

def hexrgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))

def duvar(t, w=1920, h=1080, seed=7):
    """Sıvı cam görünümlü duvar kağıdı: bulanık renkli lekeler + ince parlama + doku."""
    rnd = random.Random(seed + hash(t["id"]) % 1000)
    img = Image.new("RGB", (w, h), t["taban"])
    blobs = Image.new("RGB", (w, h), (0, 0, 0))
    d = ImageDraw.Draw(blobs)
    for i in range(7):
        c = t["leke"][i % 3]
        r = rnd.randint(int(h * 0.18), int(h * 0.38))
        x, y = rnd.randint(0, w), rnd.randint(0, h)
        d.ellipse([x - r, y - r, x + r, y + r], fill=c)
    blobs = blobs.filter(ImageFilter.GaussianBlur(h * 0.11))
    if t["koyu"]:
        img = ImageChops.add(img, blobs.point(lambda v: int(v * 0.72)))
    else:
        mask = blobs.convert("L").point(lambda v: min(255, int(v * 1.1)))
        tint = blobs.point(lambda v: min(255, int(v * 0.55 + 120)))
        img = Image.composite(tint, img, mask)
    # cam şerit (parlak eğri)
    glass = Image.new("RGBA", (w, h), (255, 255, 255, 0))
    g = ImageDraw.Draw(glass)
    for k in range(3):
        off = h * (0.15 + 0.22 * k)
        pts = [(x, off + math.sin(x / w * math.pi * (1.4 + k * .3) + k) * h * 0.12) for x in range(0, w + 40, 40)]
        g.line(pts, fill=(255, 255, 255, 38 if t["koyu"] else 70), width=int(h * 0.06))
    glass = glass.filter(ImageFilter.GaussianBlur(h * 0.02))
    img = Image.alpha_composite(img.convert("RGBA"), glass).convert("RGB")
    # ince doku (kumlama)
    noise = Image.effect_noise((w, h), 18).convert("RGB")
    img = Image.blend(img, ImageChops.overlay(img, noise), 0.07)
    return img

def _grad_circle(size, c1, c2):
    g = Image.new("RGB", (size, size))
    d = ImageDraw.Draw(g)
    for y in range(size):
        t = y / size
        d.line([(0, y), (size, y)], fill=tuple(int(c1[i] * (1 - t) + c2[i] * t) for i in range(3)))
    return g

def logo(biçim, aksan, size=256):
    """Dört farklı biçim, hepsinde N harfi. aksan: '#rrggbb'."""
    s = size * 2  # kenar yumuşatma için 2x çiz
    a = hexrgb(aksan)
    b = tuple(min(255, int(v * 0.55 + 40)) for v in a)
    im = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = s // 2
    f = _font(int(s * 0.46))
    if biçim == "halka":
        m = Image.new("L", (s, s), 0); ImageDraw.Draw(m).ellipse([s*.05, s*.05, s*.95, s*.95], fill=255)
        im.paste(_grad_circle(s, a, b), (0, 0), m)
        d.ellipse([s*.17, s*.17, s*.83, s*.83], fill=(10, 14, 36, 235))
        d.text((c, c), "N", font=f, fill=(255, 255, 255), anchor="mm")
    elif biçim == "kare":
        m = Image.new("L", (s, s), 0); ImageDraw.Draw(m).rounded_rectangle([s*.06, s*.06, s*.94, s*.94], radius=int(s*.24), fill=255)
        im.paste(_grad_circle(s, a, b), (0, 0), m)
        gl = Image.new("RGBA", (s, s), (0, 0, 0, 0))
        ImageDraw.Draw(gl).rounded_rectangle([s*.06, s*.06, s*.94, s*.5], radius=int(s*.24), fill=(255, 255, 255, 45))
        gl.putalpha(ImageChops.multiply(gl.getchannel("A"), m))
        im = Image.alpha_composite(im, gl); d = ImageDraw.Draw(im)
        d.text((c, c + s*.01), "N", font=f, fill=(255, 255, 255), anchor="mm")
    elif biçim == "yildiz":
        pts = []
        for i in range(8):
            r = s * .47 if i % 2 == 0 else s * .2
            ang = math.pi / 4 * i - math.pi / 2
            pts.append((c + r * math.cos(ang), c + r * math.sin(ang)))
        m = Image.new("L", (s, s), 0); ImageDraw.Draw(m).polygon(pts, fill=255)
        im.paste(_grad_circle(s, a, b), (0, 0), m)
        d.text((c, c), "N", font=_font(int(s * .27)), fill=(12, 14, 40), anchor="mm")
    else:  # damla
        m = Image.new("L", (s, s), 0); ImageDraw.Draw(m).ellipse([s*.08, s*.08, s*.92, s*.92], fill=255)
        im.paste(_grad_circle(s, b, a), (0, 0), m)
        gl = Image.new("RGBA", (s, s), (0, 0, 0, 0))
        ImageDraw.Draw(gl).ellipse([s*.2, s*.14, s*.62, s*.4], fill=(255, 255, 255, 70))
        im = Image.alpha_composite(im, gl); d = ImageDraw.Draw(im)
        d.text((c, c + s*.02), "N", font=f, fill=(255, 255, 255), anchor="mm")
    return im.resize((size, size), Image.LANCZOS)

def wordmark(w, h, aksan="#ffffff", koyu=True):
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(im).text((w // 2, h // 2), "NurOS", font=_font(int(h * .6)),
                            fill=(255, 255, 255) if koyu else (20, 25, 50), anchor="mm")
    return im

def duvar_logolu(t, w, h):
    img = duvar(t, w, h).convert("RGBA")
    ls = int(min(w, h) * 0.22)
    img.alpha_composite(logo(t["logo"], t["aksan"], ls), ((w - ls) // 2, h // 2 - int(ls * .75)))
    wm = wordmark(int(ls * 1.8), int(ls * .38), koyu=t["koyu"])
    img.alpha_composite(wm, ((w - wm.width) // 2, h // 2 + int(ls * .38)))
    return img.convert("RGB")

def uret(cikis):
    os.makedirs(cikis, exist_ok=True)
    for t in TEMALAR:
        duvar(t).save(f"{cikis}/duvar-{t['id']}.jpg", quality=90)
        logo(t["logo"], t["aksan"], 256).save(f"{cikis}/logo-{t['id']}.png")
    for i, t in enumerate(TEMALAR):
        pass
    json.dump(TEMALAR, open(f"{cikis}/temalar.json", "w"), ensure_ascii=False)
    logo("halka", "#8b6cff", 256).save(f"{cikis}/logo.png")

if __name__ == "__main__":
    uret(sys.argv[1])
NURDOSYA_gfx_py

cat > $R/usr/local/bin/nur-island <<'NURDOSYA_nur_island'
#!/usr/bin/python3
"""NurOS Dinamik Ada: ekranın üstünde duran, üzerine gelince açılan küçük kontrol adası."""
import glob, json, os, subprocess, sys, time
from PyQt6.QtCore import (Qt, QTimer, QRect, QPropertyAnimation, QEasingCurve, QRectF, QSize, QPoint)
from PyQt6.QtGui import QColor, QPainter, QPainterPath, QFont, QPen, QBrush, QLinearGradient
from PyQt6.QtWidgets import QApplication, QWidget

AYAR = os.path.expanduser("~/.config/nuros-tema.json")
KAPALI = (230, 44)      # küçük hap
ACIK = (580, 190)       # genişlemiş ada
UST = 10                # ekranın üstünden boşluk

def ayar():
    try:
        return json.load(open(AYAR))
    except Exception:
        return {"id": "aurora", "aksan": "#8b6cff"}

def calistir(*a):
    try:
        subprocess.Popen(list(a), stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL, start_new_session=True)
    except Exception:
        pass

def pil():
    for p in glob.glob("/sys/class/power_supply/BAT*/capacity"):
        try:
            return int(open(p).read().strip())
        except Exception:
            pass
    return None

def ses():
    try:
        o = subprocess.run(["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"], capture_output=True, text=True, timeout=1).stdout
        return int(float(o.split()[1]) * 100)
    except Exception:
        return None

class Ada(QWidget):
    def __init__(self):
        super().__init__()
        self.setWindowFlags(Qt.WindowType.FramelessWindowHint | Qt.WindowType.WindowStaysOnTopHint |
                            Qt.WindowType.Tool | Qt.WindowType.NoDropShadowWindowHint)
        self.setAttribute(Qt.WidgetAttribute.WA_TranslucentBackground)
        self.setMouseTracking(True)
        self.acik = False
        self.aksan = QColor(ayar().get("aksan", "#8b6cff"))
        self.butonlar = []
        self.ayarla(KAPALI)
        self.anim = QPropertyAnimation(self, b"geometry")
        self.anim.setDuration(380)
        self.anim.setEasingCurve(QEasingCurve.Type.OutBack)
        self.kapat_zamanlayici = QTimer(self, singleShot=True, interval=700)
        self.kapat_zamanlayici.timeout.connect(lambda: self.degistir(False))
        t = QTimer(self, interval=1000); t.timeout.connect(self.guncelle); t.start()
        t2 = QTimer(self, interval=2500); t2.timeout.connect(self.tema_oku); t2.start()
        self.pil, self.ses = pil(), ses()
        self.show()

    def ekran(self):
        return QApplication.primaryScreen().geometry()

    def hedef(self, boyut):
        e = self.ekran()
        return QRect(e.x() + (e.width() - boyut[0]) // 2, e.y() + UST, boyut[0], boyut[1])

    def ayarla(self, boyut):
        self.setGeometry(self.hedef(boyut))

    def tema_oku(self):
        self.aksan = QColor(ayar().get("aksan", "#8b6cff")); self.update()

    def guncelle(self):
        if int(time.time()) % 5 == 0:
            self.pil, self.ses = pil(), ses()
        self.update()

    def degistir(self, ac):
        if ac == self.acik:
            return
        self.acik = ac
        self.anim.stop()
        self.anim.setStartValue(self.geometry())
        self.anim.setEndValue(self.hedef(ACIK if ac else KAPALI))
        self.anim.start()

    def enterEvent(self, e):
        self.kapat_zamanlayici.stop(); self.degistir(True)

    def leaveEvent(self, e):
        self.kapat_zamanlayici.start()

    def mousePressEvent(self, e):
        if not self.acik:
            self.degistir(True); return
        for r, komut in self.butonlar:
            if r.contains(e.position().toPoint()):
                if komut == "tema":
                    calistir("nur-tema", "sonraki")
                elif komut == "hafif":
                    calistir("nur-tema", "hafif")
                elif komut == "ses+":
                    calistir("wpctl", "set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@", "5%+")
                elif komut == "ses-":
                    calistir("wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", "5%-")
                else:
                    calistir(*komut.split())
                return

    def paintEvent(self, e):
        p = QPainter(self)
        p.setRenderHint(QPainter.RenderHint.Antialiasing)
        w, h = self.width(), self.height()
        yaricap = min(h / 2, 34) if self.acik or h > 60 else h / 2
        yol = QPainterPath(); yol.addRoundedRect(QRectF(0.5, 0.5, w - 1, h - 1), yaricap, yaricap)
        g = QLinearGradient(0, 0, 0, h)
        g.setColorAt(0, QColor(18, 18, 24)); g.setColorAt(1, QColor(0, 0, 0))
        p.fillPath(yol, QBrush(g))
        p.setPen(QPen(QColor(255, 255, 255, 38), 1)); p.drawPath(yol)
        # içerik: genişlik açılmaya yakınsa göster
        oran = max(0.0, min(1.0, (w - KAPALI[0]) / (ACIK[0] - KAPALI[0])))
        t = time.localtime()
        # küçük hap
        p.setOpacity(1.0 - oran)
        p.setBrush(self.aksan); p.setPen(Qt.PenStyle.NoPen)
        p.drawEllipse(QPoint(24, h // 2), 5, 5)
        p.setPen(QColor("white")); p.setFont(QFont("Sans", 13, QFont.Weight.DemiBold))
        p.drawText(QRect(0, 0, w, h), Qt.AlignmentFlag.AlignCenter, time.strftime("%H:%M", t))
        extra = ("%%%d" % self.pil) if self.pil is not None else ""
        p.setFont(QFont("Sans", 10)); p.setPen(QColor(255, 255, 255, 170))
        p.drawText(QRect(0, 0, w - 16, h), Qt.AlignmentFlag.AlignRight | Qt.AlignmentFlag.AlignVCenter, extra)
        # büyük ada
        p.setOpacity(oran ** 2)
        self.butonlar = []
        if oran > 0.6:
            p.setPen(QColor("white")); p.setFont(QFont("Sans", 38, QFont.Weight.Light))
            p.drawText(QRect(28, 14, 260, 64), Qt.AlignmentFlag.AlignLeft | Qt.AlignmentFlag.AlignVCenter, time.strftime("%H:%M", t))
            gunler = ["Pazartesi", "Salı", "Çarşamba", "Perşembe", "Cuma", "Cumartesi", "Pazar"]
            aylar = ["", "Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran", "Temmuz", "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık"]
            p.setFont(QFont("Sans", 11)); p.setPen(QColor(255, 255, 255, 170))
            p.drawText(QRect(30, 70, 280, 24), Qt.AlignmentFlag.AlignLeft, "%d %s, %s" % (t.tm_mday, aylar[t.tm_mon], gunler[t.tm_wday]))
            # sağ üst: pil ve ses
            p.setFont(QFont("Sans", 11, QFont.Weight.DemiBold)); p.setPen(QColor("white"))
            bilgi = []
            if self.pil is not None: bilgi.append("Pil %%%d" % self.pil)
            if self.ses is not None: bilgi.append("Ses %%%d" % self.ses)
            p.drawText(QRect(w - 220, 20, 190, 24), Qt.AlignmentFlag.AlignRight, "   ".join(bilgi))
            # ses düğmeleri
            self.dugme(p, QRect(w - 100, 52, 34, 28), "−", "ses-")
            self.dugme(p, QRect(w - 62, 52, 34, 28), "+", "ses+")
            # alt sıra: hızlı eylemler
            eylemler = [("Tarayıcı", "nur-tarayici"), ("Android", "waydroid show-full-ui"), ("Ayarlar", "systemsettings"),
                        ("Tema", "tema"), ("Hafif/Cam", "hafif")]
            gen, bos = 92, 10
            x0 = (w - (len(eylemler) * gen + (len(eylemler) - 1) * bos)) // 2
            for i, (ad, k) in enumerate(eylemler):
                self.dugme(p, QRect(x0 + i * (gen + bos), h - 62, gen, 42), ad, k, aksan=(k == "tema"))
        p.end()

    def dugme(self, p, r, yazi, komut, aksan=False):
        yol = QPainterPath(); yol.addRoundedRect(QRectF(r), r.height() / 2.4, r.height() / 2.4)
        renk = QColor(self.aksan) if aksan else QColor(255, 255, 255, 30)
        if aksan: renk.setAlpha(200)
        p.fillPath(yol, renk)
        p.setPen(QColor("white")); p.setFont(QFont("Sans", 10, QFont.Weight.DemiBold))
        p.drawText(r, Qt.AlignmentFlag.AlignCenter, yazi)
        self.butonlar.append((r, komut))

if __name__ == "__main__":
    app = QApplication(sys.argv)
    app.setQuitOnLastWindowClosed(False)
    ada = Ada()
    sys.exit(app.exec())
NURDOSYA_nur_island

cat > $R/usr/local/bin/nur-tema <<'NURDOSYA_nur_tema'
#!/usr/bin/python3
"""NurOS tema değiştirici.  Kullanım: nur-tema [sonraki | hafif | <tema-adı>]"""
import json, os, subprocess, sys

DIR = "/usr/share/nuros"
AYAR = os.path.expanduser("~/.config/nuros-tema.json")
TEMALAR = json.load(open(DIR + "/temalar.json"))

def sh(*a):
    try:
        subprocess.run(list(a), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=20)
    except Exception:
        pass

def oku():
    try:
        return json.load(open(AYAR))
    except Exception:
        return {}

def yaz(d):
    os.makedirs(os.path.dirname(AYAR), exist_ok=True)
    json.dump(d, open(AYAR, "w"))

def kwin_yenile():
    for q in ("qdbus6", "qdbus-qt6", "qdbus"):
        r = subprocess.run(["which", q], capture_output=True)
        if r.returncode == 0:
            sh(q, "org.kde.KWin", "/KWin", "reconfigure"); return

def baslat_logosu(logo):
    js = ('panels().forEach(function(p){p.widgets().forEach(function(w){'
          'if(w.type=="org.kde.plasma.kickoff"||w.type=="org.kde.plasma.kicker"||w.type=="org.kde.plasma.kickerdash"){'
          'w.currentConfigGroup=["General"];w.writeConfig("icon","%s");w.reloadConfig();}});});' % logo)
    sh("gdbus", "call", "--session", "--dest", "org.kde.plasmashell", "--object-path", "/PlasmaShell",
       "--method", "org.kde.PlasmaShell.evaluateScript", js)

def uygula(t):
    a = oku(); a.update({"id": t["id"], "aksan": t["aksan"]}); yaz(a)
    sh("plasma-apply-wallpaperimage", f"{DIR}/duvar-{t['id']}.jpg")
    sh("plasma-apply-colorscheme", "BreezeDark" if t["koyu"] else "BreezeLight")
    sh("plasma-apply-colorscheme", "--accent-color", t["aksan"])
    sh("kwriteconfig6", "--file", "kdeglobals", "--group", "General", "--key", "AccentColor",
       ",".join(str(int(t["aksan"][i:i + 2], 16)) for i in (1, 3, 5)))
    baslat_logosu(f"{DIR}/logo-{t['id']}.png")

def hafif():
    a = oku(); acik = not a.get("hafif", False); a["hafif"] = acik; yaz(a)
    sh("kwriteconfig6", "--file", "kwinrc", "--group", "Plugins", "--key", "blurEnabled", "false" if acik else "true")
    sh("kwriteconfig6", "--file", "kdeglobals", "--group", "KDE", "--key", "AnimationDurationFactor", "0" if acik else "0.7")
    kwin_yenile()

def main():
    arg = sys.argv[1] if len(sys.argv) > 1 else "sonraki"
    if arg == "hafif":
        hafif(); return
    ids = [t["id"] for t in TEMALAR]
    if arg == "sonraki":
        simdi = oku().get("id")
        i = (ids.index(simdi) + 1) % len(ids) if simdi in ids else 0
        t = TEMALAR[i]
    else:
        t = next((x for x in TEMALAR if x["id"] == arg or x["ad"].lower() == arg.lower()), TEMALAR[0])
    uygula(t)

main()
NURDOSYA_nur_tema

cat > $R/usr/local/bin/nur-ui-kur <<'NURDOSYA_nur_ui_kur'
#!/bin/sh
# İlk girişte bir kez: dock'u alta yerleştir, cam efektlerini aç, ilk temayı uygula, Dinamik Ada'yı başlat.
F="$HOME/.config/nur-ui-tamam"
if [ ! -e "$F" ]; then
  for i in 1 2 3 4 5 6 7 8 9 10; do
    sleep 3
    gdbus call --session --dest org.kde.plasmashell --object-path /PlasmaShell \
      --method org.kde.PlasmaShell.evaluateScript \
      'panels().forEach(function(p){try{p.location="bottom"}catch(e){} try{p.floating=true}catch(e){} try{p.lengthMode="fit"}catch(e){} try{p.alignment="center"}catch(e){} try{p.height=56}catch(e){} try{p.opacityMode="translucent"}catch(e){}});' \
      >/dev/null 2>&1 && break
  done
  kwriteconfig6 --file kwinrc --group Plugins --key blurEnabled true
  kwriteconfig6 --file kwinrc --group Effect-blur --key BlurStrength 10
  kwriteconfig6 --file kwinrc --group Effect-blur --key NoiseStrength 5
  kwriteconfig6 --file kdeglobals --group KDE --key AnimationDurationFactor 0.7
  nur-tema aurora
  touch "$F"
fi
# Dinamik Ada (XWayland üzerinden, konumu kendisi belirler)
pgrep -u "$USER" -f nur-island >/dev/null 2>&1 || (QT_QPA_PLATFORM=xcb nur-island || nur-island) &
wait
NURDOSYA_nur_ui_kur

cat > $R/usr/local/bin/nur-tarayici <<'NURDOSYA_nur_tarayici'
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
NURDOSYA_nur_tarayici

cat > $R/usr/local/bin/nur-android-kur <<'NURDOSYA_nur_android_kur'
#!/bin/sh
# Android (Waydroid) kurulumu — ilk kez çalıştırılır, internet gerekir
command -v waydroid >/dev/null 2>&1 || sudo dnf -y install waydroid
sudo waydroid init
sudo systemctl enable --now waydroid-container
echo
echo "Bitti. Şimdi menüden Waydroid'i açabilirsin (Android uygulamaları için)."
read -r x
NURDOSYA_nur_android_kur

cat > $R/usr/share/nuros/setup-image.sh <<'NURDOSYA_setup_image_sh'
#!/bin/bash
# Görüntünün içinde (kiwi config.sh sonunda) çalışır: kimlik, açılış animasyonu, kurulum adı.
. /usr/lib/os-release
SURUM="$VERSION_ID"; PLAT="$PLATFORM_ID"

cat > /usr/lib/os-release <<E
NAME="NurOS"
PRETTY_NAME="NurOS"
ID=nuros
ID_LIKE="fedora"
VERSION_ID=$SURUM
VERSION="1.0"
PLATFORM_ID="$PLAT"
HOME_URL="https://github.com/abdufindik123-sudo/NurOS"
E
ln -sf ../usr/lib/os-release /etc/os-release
for f in /etc/fedora-release /etc/redhat-release; do
  [ -e "$f" ] && echo "NurOS release 1.0" > "$f"
done
printf 'NurOS \\r (\\l)\n\n' > /etc/issue
printf 'NurOS\n' > /etc/issue.net
: > /etc/motd

# Açılış animasyonu
T=/usr/share/plymouth/themes/nuros
mkdir -p "$T"
cp /usr/share/nuros/logo-aurora.png "$T/logo.png"
cat > "$T/nuros.plymouth" <<E
[Plymouth Theme]
Name=NurOS
Description=NurOS
ModuleName=script

[script]
ImageDir=$T
ScriptFile=$T/nuros.script
E
cat > "$T/nuros.script" <<'E'
Window.SetBackgroundTopColor(0.03, 0.04, 0.12);
Window.SetBackgroundBottomColor(0.20, 0.10, 0.45);
img = Image("logo.png");
spr = Sprite(img);
spr.SetX(Window.GetWidth() / 2 - img.GetWidth() / 2);
spr.SetY(Window.GetHeight() / 2 - img.GetHeight() / 2);
E
plymouth-set-default-theme nuros 2>/dev/null || true

# Kurulum sihirbazı kısayollarında Fedora yerine NurOS yazsın
for f in /usr/share/applications/liveinst.desktop /usr/share/applications/*nstaller*.desktop /usr/share/applications/*anaconda*.desktop; do
  [ -f "$f" ] || continue
  sed -i 's/Fedora/NurOS/g; s#^Icon=.*#Icon=/usr/share/nuros/logo-aurora.png#' "$f"
done

# Android (Waydroid): depoda varsa şimdi kur, yoksa menüdeki "Android'i Kur" sonradan kurar
dnf -y install waydroid >/dev/null 2>&1 || true
exit 0
NURDOSYA_setup_image_sh

chmod +x $R/usr/local/bin/* $R/usr/share/nuros/setup-image.sh

# Temalar, duvar kağıtları ve logolar (5 tema, 4 logo biçimi)
python3 "$W/gfx.py" $R/usr/share/nuros

cat > $R/usr/share/applications/nur-tarayici.desktop <<'E'
[Desktop Entry]
Type=Application
Name=Nur Tarayıcı
Exec=nur-tarayici %u
Icon=/usr/share/nuros/logo-okyanus.png
Categories=Network;WebBrowser;
MimeType=x-scheme-handler/http;x-scheme-handler/https;text/html;
E
cat > $R/usr/share/applications/nur-android-kur.desktop <<'E'
[Desktop Entry]
Type=Application
Name=Android'i Kur (ilk kez)
Exec=nur-android-kur
Terminal=true
Icon=/usr/share/nuros/logo-gunbati.png
Categories=System;
E
cat > $R/usr/share/applications/nur-tema.desktop <<'E'
[Desktop Entry]
Type=Application
Name=NurOS Tema Değiştir
Exec=nur-tema sonraki
Icon=/usr/share/nuros/logo-gece.png
Categories=Settings;
E
cat > $R/etc/xdg/autostart/nur-ui-kur.desktop <<'E'
[Desktop Entry]
Type=Application
Name=NurOS Arayüz
Exec=nur-ui-kur
OnlyShowIn=KDE;
E
cat > $R/etc/xdg/baloofilerc <<'E'
[Basic Settings]
Indexing-Enabled=false
E

# Ekstra paketler (Fedora.kiwi içine eklenir)
grep -q 'KDE-Desktop-Live' Fedora.kiwi || { echo "HATA: KDE-Desktop-Live profili bulunamadı"; exit 1; }
python3 - <<'PYEK'
p = "Fedora.kiwi"
s = open(p, encoding="utf-8").read()
ek = ('<packages type="image" profiles="KDE-Desktop-Live">'
      '<package name="python3-pyqt6"/><package name="python3-pyqt6-webengine"/>'
      '<package name="wireplumber"/></packages>\n')
i = s.rfind("</image>")
open(p, "w", encoding="utf-8").write(s[:i] + ek + s[i:])
PYEK

# config.sh'in sonuna kimlik/açılış ayarlarımızı çağır
python3 - <<'PYCFG'
p = "config.sh"
satir = open(p, encoding="utf-8").read().rstrip("\n").split("\n")
while satir and satir[-1].strip() in ("exit 0", ""):
    satir.pop()
satir += ["bash /usr/share/nuros/setup-image.sh || true", "exit 0"]
open(p, "w", encoding="utf-8").write("\n".join(satir) + "\n")
PYCFG

# Açılış menüsünde Fedora yazan başlıkları NurOS yap (yollara dokunmadan)
for f in grub-*.iso-template; do
  [ -f "$f" ] && sed -i '/menuentry\|submenu/ s/Fedora/NurOS/g' "$f"
done

# Derle
OUT="$W/cikti"
./kiwi-build --kiwi-file=Fedora.kiwi --image-type=iso --image-profile=KDE-Desktop-Live --output-dir "$OUT"
ISO=$(find "$OUT" -name '*.iso' | head -1)
[ -n "$ISO" ] || { echo "HATA: ISO bulunamadı"; ls -R "$OUT" | head -50; exit 1; }
cp "$ISO" "$W/NurOS.iso"
echo "Hazır: $W/NurOS.iso"
