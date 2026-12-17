#pragma once
#include <QElapsedTimer>
#include <QFileSystemWatcher>
#include <QObject>
#include <QTimer>
#include <QVariant>
#include <functional>

class QProcess;

// Reemplaza EWW_CPU / EWW_RAM / EWW_BATTERY y los scripts listen_*.sh, get_bt*.sh,
// battery_time.sh y getgpuamd.sh. Todo se lee de /proc, /sys y D-Bus;
// solo NetworkManager usa nmcli (asíncrono, cada 10 s).
class SysInfo : public QObject {
    Q_OBJECT
    Q_PROPERTY(double cpu READ cpu NOTIFY cpuChanged)
    Q_PROPERTY(int cpuTemp READ cpuTemp NOTIFY cpuChanged)
    Q_PROPERTY(QVariantList cores READ cores NOTIFY cpuChanged) // % por núcleo

    Q_PROPERTY(double ramPerc READ ramPerc NOTIFY ramChanged)
    Q_PROPERTY(double ramUsedMiB READ ramUsedMiB NOTIFY ramChanged)
    Q_PROPERTY(double ramTotalMiB READ ramTotalMiB NOTIFY ramChanged)
    // {availMiB, cachedMiB, buffersMiB, sharedMiB, swapUsedMiB, swapTotalMiB}
    Q_PROPERTY(QVariantMap ramInfo READ ramInfo NOTIFY ramChanged)

    Q_PROPERTY(QString diskPerc READ diskPerc NOTIFY diskChanged)
    Q_PROPERTY(QString diskUsed READ diskUsed NOTIFY diskChanged)
    Q_PROPERTY(QString diskTotal READ diskTotal NOTIFY diskChanged)
    // {perc (0..100), avail, device, fsType, mount}
    Q_PROPERTY(QVariantMap diskInfo READ diskInfo NOTIFY diskChanged)

    Q_PROPERTY(bool hasBattery READ hasBattery NOTIFY batteryChanged)
    Q_PROPERTY(int batCapacity READ batCapacity NOTIFY batteryChanged)
    Q_PROPERTY(QString batStatus READ batStatus NOTIFY batteryChanged)
    Q_PROPERTY(QString batTime READ batTime NOTIFY batteryChanged)

    Q_PROPERTY(bool ethConnected READ ethConnected NOTIFY networkChanged)
    Q_PROPERTY(int wifiSignal READ wifiSignal NOTIFY networkChanged) // -1 = sin wifi
    Q_PROPERTY(QString wifiName READ wifiName NOTIFY networkChanged)
    // {iface, type (wifi|ethernet|""), connection, ssid, signal, rate, freq, band, channel,
    //  security, bssid, ip, gateway, dns, ethSpeed}
    Q_PROPERTY(QVariantMap netInfo READ netInfo NOTIFY networkChanged)
    Q_PROPERTY(double netRx READ netRx NOTIFY trafficChanged)   // bytes/s de bajada
    Q_PROPERTY(double netTx READ netTx NOTIFY trafficChanged)   // bytes/s de subida

    Q_PROPERTY(QString btStatus READ btStatus NOTIFY bluetoothChanged) // off | on | connected
    Q_PROPERTY(QString btName READ btName NOTIFY bluetoothChanged)
    // [{name, address, icon, battery (-1 = desconocida), paired, trusted}] conectados
    Q_PROPERTY(QVariantList btDevices READ btDevices NOTIFY bluetoothChanged)
    Q_PROPERTY(QVariantMap btAdapter READ btAdapter NOTIFY bluetoothChanged) // {name, address, powered, discoverable}

    // Mandos conectados (udev ID_INPUT_JOYSTICK): [{name, vendorName, connection, usbProduct,
    //  vendorId, productId, driver, address, battery (-1), batteryStatus, event}]
    Q_PROPERTY(QVariantList gamepads READ gamepads NOTIFY gamepadsChanged)

    // [{name, temp, usage, memUsed, memTotal (MB), dedicated, suspended}]
    Q_PROPERTY(QVariantList gpus READ gpus NOTIFY gpusChanged)
    Q_PROPERTY(bool gpuEnabled READ gpuEnabled WRITE setGpuEnabled NOTIFY gpuEnabledChanged)

public:
    explicit SysInfo(QObject *parent = nullptr);

    double cpu() const { return m_cpu; }
    int cpuTemp() const { return m_cpuTemp; }
    QVariantList cores() const { return m_cores; }
    double ramPerc() const { return m_ramPerc; }
    double ramUsedMiB() const { return m_ramUsed; }
    double ramTotalMiB() const { return m_ramTotal; }
    QVariantMap ramInfo() const { return m_ramInfo; }
    QString diskPerc() const { return m_diskPerc; }
    QString diskUsed() const { return m_diskUsed; }
    QString diskTotal() const { return m_diskTotal; }
    QVariantMap diskInfo() const { return m_diskInfo; }
    bool hasBattery() const { return !m_batPath.isEmpty(); }
    int batCapacity() const { return m_batCapacity; }
    QString batStatus() const { return m_batStatus; }
    QString batTime() const { return m_batTime; }
    bool ethConnected() const { return m_eth; }
    int wifiSignal() const { return m_wifiSignal; }
    QString wifiName() const { return m_wifiName; }
    QString btStatus() const { return m_btStatus; }
    QString btName() const { return m_btName; }
    QVariantMap netInfo() const { return m_netInfo; }
    double netRx() const { return m_rx; }
    double netTx() const { return m_tx; }
    QVariantList btDevices() const { return m_btDevices; }
    QVariantMap btAdapter() const { return m_btAdapter; }
    QVariantList gamepads() const { return m_gamepads; }
    QVariantList gpus() const { return m_gpus; }
    bool gpuEnabled() const { return m_gpuTimer.isActive(); }
    void setGpuEnabled(bool on);

    // Fuerza una relectura (p. ej. después de hacer clic en red/bluetooth)
    Q_INVOKABLE void refreshNetwork();
    Q_INVOKABLE void refreshBluetooth();
    Q_INVOKABLE void refreshGamepads();
    Q_INVOKABLE void refreshDisk() { readDisk(); }

signals:
    void cpuChanged();
    void ramChanged();
    void diskChanged();
    void batteryChanged();
    void networkChanged();
    void bluetoothChanged();
    void gpusChanged();
    void gpuEnabledChanged();
    void trafficChanged();
    void gamepadsChanged();

private:
    void readCpu();
    void readTemp();
    void readRam();
    void readDisk();
    void readBattery();
    void readGpus();
    void detectGpus();
    void readTraffic();
    void nmcli(const QStringList &args, std::function<void(const QString &)> done);

    QTimer m_fast, m_temp, m_disk, m_bat, m_net, m_bt, m_gpuTimer;

    QList<quint64> m_prevIdle, m_prevTotal; // [0] = total, [1..] = núcleos
    double m_cpu = 0;
    QVariantList m_cores;
    int m_cpuTemp = 0;
    QString m_tempPath;

    double m_ramPerc = 0, m_ramUsed = 0, m_ramTotal = 0;
    QString m_diskPerc = "0%", m_diskUsed = "0G", m_diskTotal = "0G";
    QVariantMap m_ramInfo, m_diskInfo;

    QString m_batPath;
    int m_batCapacity = 0;
    QString m_batStatus;
    QString m_batTime = QStringLiteral("Calculando...");

    bool m_netBusy = false;
    bool m_eth = false;
    int m_wifiSignal = -1;
    QString m_wifiName;
    QVariantMap m_netInfo;
    QString m_netIface;
    quint64 m_prevRx = 0, m_prevTx = 0;
    QElapsedTimer m_trafficClock;
    double m_rx = 0, m_tx = 0;
    QVariantList m_btDevices;
    QVariantMap m_btAdapter;
    QVariantList m_gamepads;
    QTimer m_pads, m_padDebounce;
    QFileSystemWatcher m_inputWatch;

    QString m_btStatus = "off";
    QString m_btName;

    struct Gpu { QString path; QString hwmonTemp; QString name; bool dedicated; };
    QList<Gpu> m_gpuCards;
    QVariantList m_gpus;
};
