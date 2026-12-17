#include "sysinfo.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDir>
#include <QFileInfo>
#include <QSet>
#include <QFile>
#include <QProcess>
#include <QHash>
#include <QStorageInfo>
#include <cmath>

using InterfaceMap = QMap<QString, QVariantMap>;
using ManagedObjects = QMap<QDBusObjectPath, InterfaceMap>;
Q_DECLARE_METATYPE(InterfaceMap)
Q_DECLARE_METATYPE(ManagedObjects)

static QByteArray readFile(const QString &path)
{
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly))
        return {};
    return f.readAll().trimmed();
}

// Mismo formato que `df -h` (potencias de 1024, redondeo hacia arriba)
static QString humanSize(double bytes)
{
    static const char *units[] = {"B", "K", "M", "G", "T", "P"};
    int u = 0;
    while (bytes >= 1024 && u < 5) {
        bytes /= 1024;
        ++u;
    }
    if (bytes < 10 && u > 0)
        return QString::number(std::ceil(bytes * 10) / 10, 'f', 1) + units[u];
    return QString::number(std::ceil(bytes), 'f', 0) + units[u];
}

SysInfo::SysInfo(QObject *parent) : QObject(parent)
{
    qDBusRegisterMetaType<InterfaceMap>();
    qDBusRegisterMetaType<ManagedObjects>();

    // Sensor de CPU: primero x86_pkg_temp / k10temp vía thermal_zone, si no thermal_zone0
    m_tempPath = QStringLiteral("/sys/class/thermal/thermal_zone0/temp");

    for (const QString &d : QDir("/sys/class/power_supply").entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        const QString p = "/sys/class/power_supply/" + d;
        if (readFile(p + "/type") == "Battery" && readFile(p + "/present") != "0") {
            m_batPath = p;
            break;
        }
    }

    detectGpus();

    auto every = [this](QTimer &t, int ms, auto fn) {
        connect(&t, &QTimer::timeout, this, fn);
        t.start(ms);
        (this->*fn)();
    };
    every(m_fast, 1000, &SysInfo::readCpu);
    connect(&m_fast, &QTimer::timeout, this, &SysInfo::readRam);
    readRam();
    every(m_temp, 5000, &SysInfo::readTemp);
    every(m_disk, 60000, &SysInfo::readDisk);
    if (!m_batPath.isEmpty())
        every(m_bat, 5000, &SysInfo::readBattery);
    every(m_net, 10000, &SysInfo::refreshNetwork);
    every(m_bt, 5000, &SysInfo::refreshBluetooth);

    // Tráfico de red (solo lee 2 archivos de /sys por segundo)
    m_trafficClock.start();
    connect(&m_fast, &QTimer::timeout, this, &SysInfo::readTraffic);

    // Mandos: reaccionar al conectar/desconectar (/dev/input cambia) + batería cada 10 s
    m_padDebounce.setSingleShot(true);
    m_padDebounce.setInterval(800); // udev escribe sus datos un instante después del nodo
    connect(&m_padDebounce, &QTimer::timeout, this, &SysInfo::refreshGamepads);
    m_inputWatch.addPath(QStringLiteral("/dev/input"));
    connect(&m_inputWatch, &QFileSystemWatcher::directoryChanged, &m_padDebounce, qOverload<>(&QTimer::start));
    every(m_pads, 10000, &SysInfo::refreshGamepads);

    connect(&m_gpuTimer, &QTimer::timeout, this, &SysInfo::readGpus);
    m_gpuTimer.setInterval(2000);
}

void SysInfo::readCpu()
{
    QFile f("/proc/stat");
    if (!f.open(QIODevice::ReadOnly))
        return;
    QList<quint64> idles, totals;
    for (const QByteArray &line : f.readAll().split('\n')) {
        if (!line.startsWith("cpu"))
            break;
        const QList<QByteArray> p = line.simplified().split(' ');
        if (p.size() < 8)
            continue;
        quint64 total = 0;
        for (int i = 1; i < p.size(); ++i)
            total += p[i].toULongLong();
        idles << p[4].toULongLong() + p[5].toULongLong(); // idle + iowait
        totals << total;
    }
    if (totals.isEmpty())
        return;

    if (m_prevTotal.size() == totals.size()) {
        auto usage = [&](int i) {
            const double dt = double(totals[i] - m_prevTotal[i]);
            const double di = double(idles[i] - m_prevIdle[i]);
            return dt > 0 ? std::round((1.0 - di / dt) * 1000) / 10 : 0.0;
        };
        m_cpu = usage(0);
        QVariantList cores;
        for (int i = 1; i < totals.size(); ++i)
            cores << usage(i);
        m_cores = cores;
        emit cpuChanged();
    }
    m_prevTotal = totals;
    m_prevIdle = idles;
}

void SysInfo::readTemp()
{
    const int t = readFile(m_tempPath).toInt() / 1000;
    if (t != m_cpuTemp) {
        m_cpuTemp = t;
        emit cpuChanged();
    }
}

void SysInfo::readRam()
{
    QFile f("/proc/meminfo");
    if (!f.open(QIODevice::ReadOnly))
        return;
    // /proc informa tamaño 0: leemos todo de una vez (atEnd() no sirve aquí)
    QHash<QByteArray, double> kb;
    for (const QByteArray &l : f.readAll().split('\n')) {
        const int colon = l.indexOf(':');
        if (colon > 0)
            kb.insert(l.left(colon), l.mid(colon + 1).simplified().split(' ').value(0).toDouble());
    }
    const double total = kb.value("MemTotal"), avail = kb.value("MemAvailable");
    if (total <= 0)
        return;
    m_ramTotal = total / 1024;
    m_ramUsed = (total - avail) / 1024;
    m_ramPerc = std::round((total - avail) / total * 1000) / 10;
    m_ramInfo = {
        {"availMiB", avail / 1024},
        {"cachedMiB", (kb.value("Cached") + kb.value("SReclaimable")) / 1024},
        {"buffersMiB", kb.value("Buffers") / 1024},
        {"sharedMiB", kb.value("Shmem") / 1024},
        {"swapTotalMiB", kb.value("SwapTotal") / 1024},
        {"swapUsedMiB", (kb.value("SwapTotal") - kb.value("SwapFree")) / 1024},
    };
    emit ramChanged();
}

void SysInfo::readDisk()
{
    QStorageInfo s(QStringLiteral("/"));
    s.refresh();
    const double total = s.bytesTotal();
    const double used = total - double(s.bytesFree());
    const double avail = s.bytesAvailable();
    if (total <= 0)
        return;
    m_diskPerc = QString::number(int(std::ceil(used * 100 / (used + avail)))) + "%";
    m_diskUsed = humanSize(used);
    m_diskTotal = humanSize(total);
    m_diskInfo = {
        {"perc", used * 100 / (used + avail)},
        {"avail", humanSize(avail)},
        {"device", QString::fromUtf8(s.device())},
        {"fsType", QString::fromUtf8(s.fileSystemType())},
        {"mount", s.rootPath()},
    };
    emit diskChanged();
}

void SysInfo::readBattery()
{
    const int cap = readFile(m_batPath + "/capacity").toInt();
    const QString status = QString::fromUtf8(readFile(m_batPath + "/status"));

    // energy_* (µWh) / power_now (µW), o charge_* (µAh) / current_now (µA)
    double now = readFile(m_batPath + "/energy_now").toDouble();
    double full = readFile(m_batPath + "/energy_full").toDouble();
    double rate = readFile(m_batPath + "/power_now").toDouble();
    if (now <= 0) {
        now = readFile(m_batPath + "/charge_now").toDouble();
        full = readFile(m_batPath + "/charge_full").toDouble();
        rate = readFile(m_batPath + "/current_now").toDouble();
    }

    QString time = m_batTime;
    if (status == QLatin1String("Discharging") || status == QLatin1String("Charging")) {
        if (rate > 0) {
            const double hours = status == QLatin1String("Charging") ? (full - now) / rate : now / rate;
            const int mins = int(hours * 60);
            time = QStringLiteral("%1:%2").arg(mins / 60, 2, 10, QChar('0')).arg(mins % 60, 2, 10, QChar('0'));
        }
    } else {
        time = QStringLiteral("Full");
    }

    if (cap != m_batCapacity || status != m_batStatus || time != m_batTime) {
        m_batCapacity = cap;
        m_batStatus = status;
        m_batTime = time;
        emit batteryChanged();
    }
}

// Divide una línea de `nmcli -t` respetando los '\:' escapados.
static QStringList nmSplit(const QString &line)
{
    QStringList out;
    QString cur;
    for (qsizetype i = 0; i < line.size(); ++i) {
        const QChar c = line[i];
        if (c == '\\' && i + 1 < line.size()) {
            cur += line[++i];
        } else if (c == ':') {
            out << cur;
            cur.clear();
        } else {
            cur += c;
        }
    }
    out << cur;
    return out;
}

void SysInfo::nmcli(const QStringList &args, std::function<void(const QString &)> done)
{
    auto *p = new QProcess(this);
    p->setEnvironment(QProcess::systemEnvironment() << "LANG=C" << "LC_ALL=C");
    connect(p, &QProcess::finished, this, [p, done] {
        done(QString::fromUtf8(p->readAllStandardOutput()));
        p->deleteLater();
    });
    connect(p, &QProcess::errorOccurred, this, [p, done](QProcess::ProcessError e) {
        if (e == QProcess::FailedToStart) {
            done({});
            p->deleteLater();
        }
    });
    p->start(QStringLiteral("nmcli"), args);
}

// 3 pasos asíncronos: dispositivos -> redes wifi -> IP del dispositivo activo
void SysInfo::refreshNetwork()
{
    if (m_netBusy)
        return;
    m_netBusy = true;

    nmcli({"-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device"}, [this](const QString &out) {
        QString wifiDev, ethDev, wifiConn, ethConn;
        for (const QString &l : out.split('\n')) {
            const QStringList f = nmSplit(l);
            if (f.size() < 4 || f[2] != QLatin1String("connected"))
                continue;
            if (f[1] == QLatin1String("ethernet") && ethDev.isEmpty()) {
                ethDev = f[0];
                ethConn = f[3];
            } else if (f[1] == QLatin1String("wifi") && wifiDev.isEmpty()) {
                wifiDev = f[0];
                wifiConn = f[3];
            }
        }

        nmcli({"-t", "-f", "ACTIVE,SIGNAL,RATE,FREQ,CHAN,SECURITY,BSSID,SSID", "device", "wifi", "list", "--rescan", "no"},
              [this, wifiDev, ethDev, wifiConn, ethConn](const QString &out) {
            QVariantMap info;
            int signal = -1;
            QString name;
            for (const QString &l : out.split('\n')) {
                const QStringList f = nmSplit(l);
                if (f.size() < 8 || f[0] != QLatin1String("yes"))
                    continue;
                signal = f[1].toInt();
                name = f[7];
                const int freq = f[3].split(' ').value(0).toInt();
                info["ssid"] = name;
                info["signal"] = signal;
                info["rate"] = f[2];
                info["freq"] = f[3];
                info["band"] = freq >= 5925 ? "6 GHz" : freq >= 4900 ? "5 GHz" : freq > 0 ? "2.4 GHz" : "";
                info["channel"] = f[4];
                info["security"] = f[5].isEmpty() ? QStringLiteral("Abierta") : f[5];
                info["bssid"] = f[6];
                break;
            }
            const bool eth = !ethDev.isEmpty();
            const QString iface = eth ? ethDev : wifiDev;
            info["iface"] = iface;
            info["type"] = eth ? "ethernet" : wifiDev.isEmpty() ? "" : "wifi";
            info["connection"] = eth ? ethConn : wifiConn;
            if (eth) {
                const int speed = readFile("/sys/class/net/" + ethDev + "/speed").toInt();
                info["ethSpeed"] = speed > 0 ? QStringLiteral("%1 Mbit/s").arg(speed) : QString();
            }

            auto finish = [this, info, eth, signal, name, iface](QVariantMap full) {
                m_netBusy = false;
                if (iface != m_netIface) {
                    m_netIface = iface;
                    m_prevRx = m_prevTx = 0; // reinicia el cálculo de velocidad
                }
                if (eth != m_eth || signal != m_wifiSignal || name != m_wifiName || full != m_netInfo) {
                    m_eth = eth;
                    m_wifiSignal = signal;
                    m_wifiName = name;
                    m_netInfo = full;
                    emit networkChanged();
                }
            };
            if (iface.isEmpty()) {
                finish(info);
                return;
            }
            nmcli({"-t", "-f", "IP4.ADDRESS,IP4.GATEWAY,IP4.DNS", "device", "show", iface},
                  [info, finish](const QString &out) mutable {
                QStringList dns;
                for (const QString &l : out.split('\n')) {
                    const qsizetype c = l.indexOf(':');
                    if (c < 0)
                        continue;
                    const QString k = l.left(c), v = l.mid(c + 1).trimmed();
                    if (k.startsWith(QLatin1String("IP4.ADDRESS")) && !info.contains("ip"))
                        info["ip"] = v;
                    else if (k == QLatin1String("IP4.GATEWAY"))
                        info["gateway"] = v;
                    else if (k.startsWith(QLatin1String("IP4.DNS")) && !v.isEmpty())
                        dns << v;
                }
                info["dns"] = dns.join(", ");
                finish(info);
            });
        });
    });
}

void SysInfo::readTraffic()
{
    if (m_netIface.isEmpty())
        return;
    const QString base = "/sys/class/net/" + m_netIface + "/statistics/";
    const quint64 rx = readFile(base + "rx_bytes").toULongLong();
    const quint64 tx = readFile(base + "tx_bytes").toULongLong();
    const double dt = m_trafficClock.restart() / 1000.0;
    if (m_prevRx && dt > 0 && rx >= m_prevRx && tx >= m_prevTx) {
        m_rx = (rx - m_prevRx) / dt;
        m_tx = (tx - m_prevTx) / dt;
        emit trafficChanged();
    }
    m_prevRx = rx;
    m_prevTx = tx;
}

void SysInfo::refreshBluetooth()
{
    auto msg = QDBusMessage::createMethodCall("org.bluez", "/", "org.freedesktop.DBus.ObjectManager",
                                              "GetManagedObjects");
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(msg, 2000), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        QDBusPendingReply<ManagedObjects> reply = *w;
        QString status = "off", name;
        QVariantList devices;
        QVariantMap adapter;
        if (!reply.isError()) {
            const ManagedObjects objs = reply.value();
            bool powered = false;
            for (const InterfaceMap &ifaces : objs) {
                if (!ifaces.contains("org.bluez.Adapter1"))
                    continue;
                const QVariantMap a = ifaces["org.bluez.Adapter1"];
                powered = powered || a.value("Powered").toBool();
                if (adapter.isEmpty())
                    adapter = {{"name", a.value("Alias").toString()}, {"address", a.value("Address").toString()},
                               {"powered", a.value("Powered").toBool()},
                               {"discoverable", a.value("Discoverable").toBool()}};
            }
            if (powered) {
                status = "on";
                for (const InterfaceMap &ifaces : objs) {
                    const QVariantMap dev = ifaces.value("org.bluez.Device1");
                    if (!dev.value("Connected").toBool())
                        continue;
                    const QVariantMap bat = ifaces.value("org.bluez.Battery1");
                    devices << QVariantMap{{"name", dev.value("Alias").toString()},
                                           {"address", dev.value("Address").toString()},
                                           {"icon", dev.value("Icon").toString()},
                                           {"battery", bat.contains("Percentage") ? bat.value("Percentage").toInt() : -1},
                                           {"paired", dev.value("Paired").toBool()},
                                           {"trusted", dev.value("Trusted").toBool()}};
                }
                if (!devices.isEmpty()) {
                    status = "connected";
                    name = devices.first().toMap().value("name").toString();
                }
            }
        }
        if (status != m_btStatus || name != m_btName || devices != m_btDevices || adapter != m_btAdapter) {
            m_btStatus = status;
            m_btName = name;
            m_btDevices = devices;
            m_btAdapter = adapter;
            emit bluetoothChanged();
        }
    });
}

// ---------------------------------------------------------------- GPU (AMD)
// Nombre comercial desde product_name o, si no existe, desde pci.ids
// ("Rembrandt [Radeon 660M / 680M]" -> "Radeon 660M / 680M").
static QString gpuName(const QString &dev)
{
    const QString product = QString::fromUtf8(readFile(dev + "/product_name"));
    if (!product.isEmpty())
        return product;
    const QString vendor = QString::fromUtf8(readFile(dev + "/vendor")).mid(2).toLower();
    const QString device = QString::fromUtf8(readFile(dev + "/device")).mid(2).toLower();
    QFile ids("/usr/share/hwdata/pci.ids");
    if (ids.open(QIODevice::ReadOnly)) {
        bool inVendor = false;
        while (!ids.atEnd()) {
            const QByteArray l = ids.readLine();
            if (l.isEmpty() || l[0] == '#')
                continue;
            if (l[0] != '\t') {
                if (inVendor)
                    break;
                inVendor = l.startsWith(vendor.toLatin1() + "  ");
            } else if (inVendor && l.size() > 1 && l[1] != '\t' && l.mid(1).startsWith(device.toLatin1() + "  ")) {
                QString n = QString::fromUtf8(l.mid(7)).trimmed();
                const qsizetype a = n.indexOf('['), b = n.lastIndexOf(']');
                if (a >= 0 && b > a)
                    n = n.mid(a + 1, b - a - 1);
                return n;
            }
        }
    }
    return QStringLiteral("AMD GPU");
}

void SysInfo::detectGpus()
{
    struct C { QString path; QString temp; qint64 vram; QString name; };
    QList<C> cards;
    for (const QString &d : QDir("/sys/class/drm").entryList({"card*"}, QDir::Dirs | QDir::System)) {
        if (d.contains('-'))
            continue; // card1-HDMI-A-1, etc.
        const QString dev = "/sys/class/drm/" + d + "/device";
        if (!QFile::exists(dev + "/gpu_busy_percent"))
            continue;
        QString temp;
        for (const QString &h : QDir(dev + "/hwmon").entryList(QDir::Dirs | QDir::NoDotAndDotDot))
            if (QFile::exists(dev + "/hwmon/" + h + "/temp1_input")) {
                temp = dev + "/hwmon/" + h + "/temp1_input";
                break;
            }
        cards << C{dev, temp, readFile(dev + "/mem_info_vram_total").toLongLong(), gpuName(dev)};
    }
    // La de más VRAM es la dedicada; las demás, integradas.
    std::sort(cards.begin(), cards.end(), [](const C &a, const C &b) { return a.vram < b.vram; });
    for (int i = 0; i < cards.size(); ++i)
        m_gpuCards << Gpu{cards[i].path, cards[i].temp, cards[i].name, cards.size() > 1 && i == cards.size() - 1};
}

void SysInfo::setGpuEnabled(bool on)
{
    if (on == gpuEnabled())
        return;
    if (on) {
        m_gpuTimer.start();
        readGpus();
    } else {
        m_gpuTimer.stop();
    }
    emit gpuEnabledChanged();
}

void SysInfo::readGpus()
{
    QVariantList out;
    for (const Gpu &g : m_gpuCards) {
        QVariantMap m;
        m["dedicated"] = g.dedicated;
        m["name"] = g.name;
        // No despertamos una dGPU suspendida (runtime PM) solo para leerla.
        const bool suspended = readFile(g.path + "/power/runtime_status") == "suspended";
        m["suspended"] = suspended;
        m["usage"] = suspended ? 0 : readFile(g.path + "/gpu_busy_percent").toInt();
        m["temp"] = (suspended || g.hwmonTemp.isEmpty()) ? -1 : readFile(g.hwmonTemp).toInt() / 1000;
        m["memUsed"] = suspended ? 0 : int(readFile(g.path + "/mem_info_vram_used").toLongLong() / 1048576);
        m["memTotal"] = int(readFile(g.path + "/mem_info_vram_total").toLongLong() / 1048576);
        out << m;
    }
    if (out != m_gpus) {
        m_gpus = out;
        emit gpusChanged();
    }
}

// ------------------------------------------------------------------ mandos
static QString vendorName(const QString &vid)
{
    static const QHash<QString, QString> names = {
        {"3537", "GameSir"}, {"05ac", "Apple"},  {"045e", "Microsoft (Xbox)"}, {"057e", "Nintendo"},
        {"054c", "Sony"},    {"046d", "Logitech"}, {"2dc8", "8BitDo"},        {"0f0d", "Hori"},
        {"0e6f", "PDP"},     {"24c6", "PowerA"},  {"28de", "Valve"},          {"1532", "Razer"},
    };
    return names.value(vid.toLower());
}

void SysInfo::refreshGamepads()
{
    QVariantList out;
    QSet<QString> seen;
    const QStringList events = QDir("/sys/class/input").entryList({"event*"}, QDir::Dirs | QDir::System);
    for (const QString &ev : events) {
        const QString base = "/sys/class/input/" + ev;
        const QByteArray udev = readFile("/run/udev/data/c" + QString::fromLatin1(readFile(base + "/dev")));
        if (!udev.contains("ID_INPUT_JOYSTICK=1"))
            continue;
        const QString input = QFileInfo(base + "/device").canonicalFilePath(); // .../inputN
        // Fuera los dispositivos uinput (ratones falsos, RustDesk...), que viven en
        // /sys/devices/virtual/input. Los mandos Bluetooth van por uhid
        // (/sys/devices/virtual/misc/uhid/...) y esos sí cuentan.
        if (input.isEmpty() || input.contains(QLatin1String("/devices/virtual/input/")))
            continue;
        QString parent = QFileInfo(input).path(); // dispositivo HID / interfaz USB
        if (QFileInfo(parent).fileName() == QLatin1String("input"))
            parent = QFileInfo(parent).path(); // .../8-1:1.0/input/inputN -> .../8-1:1.0
        if (seen.contains(parent))
            continue;
        seen.insert(parent);

        QVariantMap m;
        const QString vid = QString::fromLatin1(readFile(input + "/id/vendor"));
        const QString pid = QString::fromLatin1(readFile(input + "/id/product"));
        const int bus = readFile(input + "/id/bustype").toInt(nullptr, 16);
        m["name"] = QString::fromUtf8(readFile(input + "/name"));
        m["vendorId"] = vid;
        m["productId"] = pid;
        m["vendorName"] = vendorName(vid);
        // Muchos mandos (GameSir incluido) se hacen pasar por otro para ser compatibles
        const QString vp = vid.toLower() + ":" + pid.toLower();
        m["mode"] = (vp == "054c:05c4" || vp == "054c:09cc") ? QStringLiteral("DualShock 4")
                  : vp == "054c:0ce6" ? QStringLiteral("DualSense")
                  : vp == "045e:028e" ? QStringLiteral("Xbox 360")
                  : vp.startsWith("045e:") ? QStringLiteral("Xbox")
                  : vp == "057e:2009" ? QStringLiteral("Switch Pro")
                  : vid.toLower() == "3537" ? QStringLiteral("Xbox 360") : QString();
        m["event"] = ev;
        m["address"] = QString::fromUtf8(readFile(input + "/uniq"));
        m["driver"] = QFileInfo(QFileInfo(parent + "/driver").canonicalFilePath()).fileName();

        // Dispositivo USB (dock / receptor): fabricante y producto
        QString usbProduct;
        for (QString d = parent; d.size() > 5; d = QFileInfo(d).path()) {
            if (QFile::exists(d + "/idVendor")) {
                const QString man = QString::fromUtf8(readFile(d + "/manufacturer"));
                const QString prod = QString::fromUtf8(readFile(d + "/product"));
                usbProduct = (man.isEmpty() || prod.contains(man) ? prod : man + " " + prod).trimmed();
                break;
            }
        }
        m["usbProduct"] = usbProduct;
        const QString lowUsb = usbProduct.toLower();
        m["connection"] = bus == 0x05 ? QStringLiteral("Bluetooth")
                        : bus == 0x03 ? (lowUsb.contains("dongle") || lowUsb.contains("receiver")
                                                 || lowUsb.contains("dock") || lowUsb.contains("2.4")
                                             ? QStringLiteral("Dock / receptor USB")
                                             : QStringLiteral("USB"))
                                      : QStringLiteral("Otro");

        // Batería (los drivers HID la publican como power_supply bajo el dispositivo)
        int battery = -1;
        QString batStatus;
        for (const QString &d : {parent, QFileInfo(parent).path(), input}) {
            for (const QString &ps : QDir(d + "/power_supply").entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
                const QString p = d + "/power_supply/" + ps;
                if (QFile::exists(p + "/capacity"))
                    battery = readFile(p + "/capacity").toInt();
                batStatus = QString::fromUtf8(readFile(p + "/status"));
                if (battery < 0)
                    batStatus += " " + QString::fromUtf8(readFile(p + "/capacity_level"));
            }
            if (battery >= 0 || !batStatus.isEmpty())
                break;
        }
        m["battery"] = battery;
        m["batteryStatus"] = batStatus.trimmed();
        out << m;
    }
    if (out != m_gamepads) {
        m_gamepads = out;
        emit gamepadsChanged();
    }
}
