#include <QApplication>
#include <QFont>
#include <QFontDatabase>
#include <QQmlApplicationEngine>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QTimer>
#include <QImage>
#include <QDebug>
#include <QLoggingCategory>
#include "musicloader.h"
#include <QQmlContext>
#include "customimage.h"
#include "gpuscopeitem.h"
#include "audiodspengine.h"
#include "traycontroller.h"

#ifdef Q_OS_WIN
#include <windows.h>
#include <QLibrary>
#include <cstdio>
#endif

#include <QFile>
#include <QPointer>
#include <QTextStream>
#include <mutex>

void myMessageOutput(QtMsgType type, const QMessageLogContext &context, const QString &msg)
{
    Q_UNUSED(type);
    Q_UNUSED(context);
    static std::mutex s_logMutex;
    std::lock_guard<std::mutex> lock(s_logMutex);
    static QFile logFile("test_run.log");
    if (!logFile.isOpen()) {
        // Prevent unbounded log growth across sessions (> 4 MB resets file)
        const QIODevice::OpenMode mode = (logFile.exists() && logFile.size() > 4 * 1024 * 1024)
            ? (QIODevice::WriteOnly | QIODevice::Truncate | QIODevice::Text)
            : (QIODevice::WriteOnly | QIODevice::Append | QIODevice::Text);
        if (!logFile.open(mode)) {
            return;
        }
    }
    QTextStream out(&logFile);
    out << msg << "\n";
    out.flush();
}

int main(int argc, char *argv[])
{
    bool hasScreenshotArg = false;
    bool hasTestSuiteArg = false;
    for (int i = 1; i < argc; ++i) {
        const QByteArray arg(argv[i]);
        if (arg == "--screenshot") hasScreenshotArg = true;
        if (arg == "--run-dsp-tests" || arg == "--run-analog-tests") hasTestSuiteArg = true;
    }
    if (hasScreenshotArg || hasTestSuiteArg) {
        qInstallMessageHandler(myMessageOutput);
    }
    if (hasTestSuiteArg && !hasScreenshotArg && qEnvironmentVariableIsEmpty("QT_QPA_PLATFORM")) {
        qputenv("QT_QPA_PLATFORM", "offscreen");
    }
#ifdef Q_OS_WIN
    SetConsoleOutputCP(CP_UTF8);
    if (GetStdHandle(STD_ERROR_HANDLE) == NULL || GetStdHandle(STD_ERROR_HANDLE) == INVALID_HANDLE_VALUE) {
        if (AttachConsole(ATTACH_PARENT_PROCESS)) {
            freopen("CONOUT$", "w", stdout);
            freopen("CONOUT$", "w", stderr);
        }
    }
#endif
    if (qEnvironmentVariableIsEmpty("QT_LOGGING_RULES")) {
        QLoggingCategory::setFilterRules(QStringLiteral("qt.multimedia.ffmpeg*.debug=false\nqt.multimedia.ffmpeg*.info=false"));
    }
    QQuickStyle::setStyle("Basic");
    qputenv("QT_QUICK_CONTROLS_STYLE", "Basic");
    QApplication app(argc, argv);
#ifdef Q_OS_WIN
    if (QFontDatabase::families().isEmpty()) {
        const QStringList systemFonts = {
            QStringLiteral("C:/Windows/Fonts/segoeui.ttf"),
            QStringLiteral("C:/Windows/Fonts/seguisb.ttf"),
            QStringLiteral("C:/Windows/Fonts/segoeuib.ttf"),
            QStringLiteral("C:/Windows/Fonts/segoeuii.ttf"),
            QStringLiteral("C:/Windows/Fonts/CascadiaMono.ttf"),
            QStringLiteral("C:/Windows/Fonts/consola.ttf")
        };
        for (const QString &fontFile : systemFonts) {
            if (QFile::exists(fontFile)) {
                QFontDatabase::addApplicationFont(fontFile);
            }
        }
    }
#endif
    QFont defaultFont;
    defaultFont.setFamily(QStringLiteral("Segoe UI"));
    defaultFont.setFamilies({QStringLiteral("Segoe UI"), QStringLiteral("Bahnschrift"), QStringLiteral("Microsoft Sans Serif"), QStringLiteral("sans-serif")});
    defaultFont.setStyleHint(QFont::SansSerif);
    app.setFont(defaultFont);

    QString screenshotPath;
    int winW = 0, winH = 0;
    int testTheme = -1;
    int testTrack = -1;
    double testSeek = -1.0;
    bool testLyrics = false;
    bool runDspTests = false;
    bool runAnalogTests = false;
    int testEqTab = -1;
    int testMotor = -1;
    int testCart = -1;
    int testTube = -1;
    int testMicroCam = -1;
    int testVibe = -1;
    bool testMiniDock = false;
    bool testCmdPalette = false;
    int testPlaylistTab = -1;
    bool testAbLoop = false;
    bool testHeroCover = false;
    int testBackdropMode = -1;
    bool testStudioHud = false;
    bool testLyricsSplit = false;
    bool testPause = false;
    int testVinylVariant = -1;
    bool testRpm45 = false;
    double testPitchPct = 0.0;
    bool testEqCurve = false;
    bool testSongInfo = false;
    int testInfoTab = 0;
    int testVizMode = -1;
    int testSlipmat = -1;
    bool testDustCover = false;
    bool testHarmonicFlow = false;
    bool testDesktopLyrics = false;
    bool testGalleryMode = false;
    bool testMoodRain = false;
    bool testCinemaMode = false;
    bool testLyricPoster = false;
    bool testQuickTour = false;
    QString testPlGroup;
    QStringList cmdArgs = QCoreApplication::arguments();
    for (int i = 1; i < cmdArgs.size(); ++i) {
        if (cmdArgs[i] == "--screenshot" && i + 1 < cmdArgs.size()) {
            screenshotPath = cmdArgs[++i];
        } else if (cmdArgs[i] == "--width" && i + 1 < cmdArgs.size()) {
            winW = cmdArgs[++i].toInt();
        } else if (cmdArgs[i] == "--height" && i + 1 < cmdArgs.size()) {
            winH = cmdArgs[++i].toInt();
        } else if (cmdArgs[i] == "--theme" && i + 1 < cmdArgs.size()) {
            testTheme = cmdArgs[++i].toInt();
        } else if (cmdArgs[i] == "--track" && i + 1 < cmdArgs.size()) {
            testTrack = cmdArgs[++i].toInt();
        } else if (cmdArgs[i] == "--seek" && i + 1 < cmdArgs.size()) {
            testSeek = cmdArgs[++i].toDouble();
        } else if (cmdArgs[i] == "--lyrics") {
            testLyrics = true;
        } else if (cmdArgs[i] == "--run-dsp-tests") {
            runDspTests = true;
        } else if (cmdArgs[i] == "--run-analog-tests") {
            runAnalogTests = true;
        } else if (cmdArgs[i] == "--motor" && i + 1 < cmdArgs.size()) {
            testMotor = cmdArgs[++i].toInt();
        } else if (cmdArgs[i] == "--cart" && i + 1 < cmdArgs.size()) {
            testCart = cmdArgs[++i].toInt();
        } else if (cmdArgs[i] == "--tube" && i + 1 < cmdArgs.size()) {
            testTube = cmdArgs[++i].toInt();
        } else if (cmdArgs[i] == "--micro-cam") {
            testMicroCam = 1;
        } else if (cmdArgs[i] == "--eq-tab" && i + 1 < cmdArgs.size()) {
            testEqTab = cmdArgs[++i].toInt();
        } else if (cmdArgs[i] == "--vibe" && i + 1 < cmdArgs.size()) {
            testVibe = cmdArgs[++i].toInt();
        } else if (cmdArgs[i] == "--mini-dock") {
            testMiniDock = true;
        } else if (cmdArgs[i] == "--cmd-palette") {
            testCmdPalette = true;
        } else if (cmdArgs[i] == "--hero-cover") {
            testHeroCover = true;
        } else if (cmdArgs[i] == "--backdrop-mode" && i + 1 < cmdArgs.size()) {
            testBackdropMode = cmdArgs[++i].toInt();
        } else if (cmdArgs[i] == "--studio-hud") {
            testStudioHud = true;
        } else if (cmdArgs[i] == "--lyrics-split") {
            testLyricsSplit = true;
        } else if (cmdArgs[i] == "--playlist-tab" && i + 1 < cmdArgs.size()) {
            testPlaylistTab = cmdArgs[++i].toInt();
        } else if (cmdArgs[i] == "--ab-loop") {
            testAbLoop = true;
        } else if (cmdArgs[i] == "--pause") {
            testPause = true;
        } else if (cmdArgs[i] == "--vinyl-variant" && i + 1 < cmdArgs.size()) {
            testVinylVariant = cmdArgs[++i].toInt();
        } else if (cmdArgs[i] == "--rpm45") {
            testRpm45 = true;
        } else if (cmdArgs[i] == "--pitch" && i + 1 < cmdArgs.size()) {
            testPitchPct = cmdArgs[++i].toDouble();
        } else if (cmdArgs[i] == "--eq-curve") {
            testEqCurve = true;
        } else if (cmdArgs[i] == "--song-info") {
            testSongInfo = true;
        } else if (cmdArgs[i] == "--info-tab" && i + 1 < cmdArgs.size()) {
            testInfoTab = cmdArgs[++i].toInt();
        } else if (cmdArgs[i] == "--viz-mode" && i + 1 < cmdArgs.size()) {
            testVizMode = cmdArgs[++i].toInt();
        } else if (cmdArgs[i] == "--slipmat" && i + 1 < cmdArgs.size()) {
            testSlipmat = cmdArgs[++i].toInt();
        } else if (cmdArgs[i] == "--dust-cover") {
            testDustCover = true;
        } else if (cmdArgs[i] == "--harmonic-flow") {
            testHarmonicFlow = true;
        } else if (cmdArgs[i] == "--desktop-lyrics") {
            testDesktopLyrics = true;
        } else if (cmdArgs[i] == "--gallery-mode") {
            testGalleryMode = true;
        } else if (cmdArgs[i] == "--mood-rain") {
            testMoodRain = true;
        } else if (cmdArgs[i] == "--cinema-mode") {
            testCinemaMode = true;
        } else if (cmdArgs[i] == "--lyric-poster") {
            testLyricPoster = true;
        } else if (cmdArgs[i] == "--quick-tour") {
            testQuickTour = true;
        } else if (cmdArgs[i] == "--pl-group" && i + 1 < cmdArgs.size()) {
            testPlGroup = cmdArgs[++i];
        }
    }

    const bool isDiagnosticRun = !screenshotPath.isEmpty() || runDspTests || runAnalogTests;
    if (!isDiagnosticRun) {
        app.setQuitOnLastWindowClosed(false);
    }

    TrayController trayController(nullptr, !isDiagnosticRun);
    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty("trayController", &trayController);
    engine.rootContext()->setContextProperty("isDiagnosticRun", isDiagnosticRun);
    qmlRegisterType<MusicLoader>("MusicLoader",1,0,"MusicLoader");
    qmlRegisterType<CustomImage>("CustomImage", 1, 0, "CustomImage");
    qmlRegisterType<CircleHitMask>("CustomImage", 1, 0, "CircleHitMask");
    qmlRegisterType<GpuScopeItem>("CustomImage", 1, 0, "GpuScopeItem");
    qmlRegisterUncreatableType<AudioDspEngine>("AudioDspEngine", 1, 0, "AudioDspEngine", "DspEngine is provided by MusicLoader");
    const QUrl url(QStringLiteral("qrc:/ASSIGMENT_MusicPlayer/Main.qml"));
    QObject::connect(&engine, &QQmlApplicationEngine::warnings, [](const QList<QQmlError> &warnings) {
        for (const auto &w : warnings) {
            fprintf(stderr, "QML_ERROR: %s\n", qPrintable(w.toString()));
        }
        fflush(stderr);
    });
    QObject::connect(&engine, &QQmlApplicationEngine::quit, &QApplication::quit);
    QObject::connect(
        &engine,
        &QQmlApplicationEngine::objectCreated,
        &app,
        [screenshotPath, winW, winH, testTheme, testTrack, testSeek, testLyrics, runDspTests, runAnalogTests, testEqTab, testMotor, testCart, testTube, testMicroCam, testVibe, testMiniDock, testCmdPalette, testPlaylistTab, testAbLoop, testHeroCover, testBackdropMode, testStudioHud, testLyricsSplit, testPause, testVinylVariant, testRpm45, testPitchPct, testEqCurve, testSongInfo, testInfoTab, testVizMode, testSlipmat, testDustCover, testHarmonicFlow, testDesktopLyrics, testGalleryMode, testMoodRain, testCinemaMode, testLyricPoster, testQuickTour, testPlGroup](QObject *obj, const QUrl &objUrl) {
            Q_UNUSED(objUrl);
            if (!obj) {
                QCoreApplication::exit(-1);
                return;
            }
#ifdef Q_OS_WIN
            if (auto mainWin = qobject_cast<QQuickWindow*>(obj)) {
                if (!QGuiApplication::platformName().contains(QStringLiteral("offscreen"), Qt::CaseInsensitive)) {
                    using DwmSetWindowAttrFn = HRESULT (WINAPI *)(HWND, DWORD, LPCVOID, DWORD);
                    static QLibrary dwmapi(QStringLiteral("dwmapi"));
                    if (auto setAttr = reinterpret_cast<DwmSetWindowAttrFn>(dwmapi.resolve("DwmSetWindowAttribute"))) {
                        const BOOL useDark = TRUE;
                        const HWND hwnd = reinterpret_cast<HWND>(mainWin->winId());
                        if (FAILED(setAttr(hwnd, 20 /* DWMWA_USE_IMMERSIVE_DARK_MODE */, &useDark, sizeof(useDark)))) {
                            setAttr(hwnd, 19, &useDark, sizeof(useDark));
                        }
                    }
                }
            }
#endif
            if (!screenshotPath.isEmpty() || runDspTests || runAnalogTests) {
                if (!screenshotPath.isEmpty()) {
                    if (auto win = qobject_cast<QQuickWindow*>(obj)) {
                        if (winW > 0 && winH > 0) {
                            win->resize(winW, winH);
                        }
                    }
                }
                const QPointer<QObject> safeObj(obj);
                if (runDspTests || runAnalogTests) {
                    QTimer::singleShot(450, obj, [safeObj, runDspTests, runAnalogTests, screenshotPath]() {
                        if (!safeObj) {
                            QCoreApplication::exit(1);
                            return;
                        }
                        bool dspOk = true;
                        bool analogOk = true;
                        if (runDspTests) {
                            QVariant okVar;
                            QMetaObject::invokeMethod(safeObj, "runDspDiagnostics", Qt::DirectConnection, Q_RETURN_ARG(QVariant, okVar));
                            dspOk = okVar.toBool();
                            fprintf(stderr, "DSP_SUITE_RESULT=%d\n", dspOk ? 1 : 0);
                            fflush(stderr);
                        }
                        if (runAnalogTests && safeObj) {
                            QVariant okVar;
                            QMetaObject::invokeMethod(safeObj, "runHyperAnalogDiagnostics", Qt::DirectConnection, Q_RETURN_ARG(QVariant, okVar));
                            analogOk = okVar.toBool();
                            fprintf(stderr, "ANALOG_SUITE_RESULT=%d\n", analogOk ? 1 : 0);
                            fflush(stderr);
                        }
                        if (screenshotPath.isEmpty()) {
                            QCoreApplication::exit((dspOk && analogOk) ? 0 : 1);
                        }
                    });
                }
                if (!screenshotPath.isEmpty()) {
                    if (testEqTab >= 0) {
                        QTimer::singleShot(1400, obj, [safeObj, testEqTab]() {
                            if (!safeObj) return;
                            QMetaObject::invokeMethod(safeObj, "openEqualizerTab",
                                Qt::DirectConnection,
                                Q_ARG(QVariant, testEqTab));
                        });
                    }
                    QTimer::singleShot(1000, obj, [safeObj, testTheme, testTrack, testLyrics]() {
                        if (!safeObj) return;
                        QMetaObject::invokeMethod(safeObj, "applyTestConfig",
                            Qt::DirectConnection,
                            Q_ARG(QVariant, testTheme),
                            Q_ARG(QVariant, testTrack),
                            Q_ARG(QVariant, -1.0),
                            Q_ARG(QVariant, testLyrics));
                    });
                    if (testMotor >= 0 || testCart >= 0 || testTube >= 0 || testMicroCam >= 0) {
                        QTimer::singleShot(1500, obj, [safeObj, testMotor, testCart, testTube, testMicroCam]() {
                            if (!safeObj) return;
                            QMetaObject::invokeMethod(safeObj, "applyAnalogTestConfig",
                                Qt::DirectConnection,
                                Q_ARG(QVariant, testMotor),
                                Q_ARG(QVariant, testCart),
                                Q_ARG(QVariant, testTube),
                                Q_ARG(QVariant, testMicroCam));
                        });
                    }
                    if (testVibe >= 0 || testMiniDock || testCmdPalette || testPlaylistTab >= 0 || testAbLoop) {
                        QTimer::singleShot(1700, obj, [safeObj, testVibe, testMiniDock, testCmdPalette, testPlaylistTab, testAbLoop]() {
                            if (!safeObj) return;
                            QMetaObject::invokeMethod(safeObj, "applyUltraTestConfig",
                                Qt::DirectConnection,
                                Q_ARG(QVariant, testVibe),
                                Q_ARG(QVariant, testMiniDock),
                                Q_ARG(QVariant, testCmdPalette),
                                Q_ARG(QVariant, testPlaylistTab),
                                Q_ARG(QVariant, testAbLoop));
                        });
                    }
                    if (testHeroCover || testStudioHud || testLyricsSplit) {
                        QTimer::singleShot(1800, obj, [safeObj, testHeroCover, testStudioHud, testLyricsSplit]() {
                            if (!safeObj) return;
                            QMetaObject::invokeMethod(safeObj, "applyVisualTestConfig",
                                Qt::DirectConnection,
                                Q_ARG(QVariant, testHeroCover),
                                Q_ARG(QVariant, testStudioHud),
                                Q_ARG(QVariant, testLyricsSplit));
                        });
                    }
                    if (testBackdropMode >= 0) {
                        QTimer::singleShot(1820, obj, [safeObj, testBackdropMode]() {
                            if (safeObj) safeObj->setProperty("artBackdropMode", testBackdropMode);
                        });
                    }
                    if (testVinylVariant >= 0 || testRpm45 || std::abs(testPitchPct) > 0.01 || testEqCurve) {
                        QTimer::singleShot(1850, obj, [safeObj, testVinylVariant, testRpm45, testPitchPct, testEqCurve]() {
                            if (!safeObj) return;
                            QMetaObject::invokeMethod(safeObj, "applyV21CollectorConfig",
                                Qt::DirectConnection,
                                Q_ARG(QVariant, testVinylVariant),
                                Q_ARG(QVariant, testRpm45),
                                Q_ARG(QVariant, testPitchPct),
                                Q_ARG(QVariant, testEqCurve));
                        });
                    }
                    if (testSongInfo || testVizMode >= 0 || testSlipmat >= 0 || testDustCover || !testPlGroup.isEmpty()) {
                        QTimer::singleShot(1900, obj, [safeObj, testSongInfo, testInfoTab, testVizMode, testSlipmat, testDustCover, testPlGroup]() {
                            if (!safeObj) return;
                            QMetaObject::invokeMethod(safeObj, "applyV22FeatureConfig",
                                Qt::DirectConnection,
                                Q_ARG(QVariant, testSongInfo),
                                Q_ARG(QVariant, testInfoTab),
                                Q_ARG(QVariant, testVizMode),
                                Q_ARG(QVariant, testSlipmat),
                                Q_ARG(QVariant, testDustCover),
                                Q_ARG(QVariant, testPlGroup));
                        });
                    }
                    if (testSeek >= 0) {
                        QTimer::singleShot(2200, obj, [safeObj, testSeek]() {
                            if (!safeObj) return;
                            QMetaObject::invokeMethod(safeObj, "applyTestConfig",
                                Qt::DirectConnection,
                                Q_ARG(QVariant, -1),
                                Q_ARG(QVariant, -1),
                                Q_ARG(QVariant, testSeek),
                                Q_ARG(QVariant, false));
                        });
                    }
                    if (testHarmonicFlow) {
                        QTimer::singleShot(2300, obj, [safeObj]() {
                            if (!safeObj) return;
                            QMetaObject::invokeMethod(safeObj, "applyHarmonicFlowTest",
                                Qt::DirectConnection);
                        });
                    }
                    if (testDesktopLyrics) {
                        QTimer::singleShot(2350, obj, [safeObj]() {
                            if (!safeObj) return;
                            QMetaObject::invokeMethod(safeObj, "applyDesktopLyricsTest",
                                Qt::DirectConnection);
                        });
                    }
                    if (testGalleryMode) {
                        QTimer::singleShot(2350, obj, [safeObj]() {
                            if (!safeObj) return;
                            QMetaObject::invokeMethod(safeObj, "applyGalleryTest", Qt::DirectConnection);
                        });
                    }
                    if (testMoodRain) {
                        QTimer::singleShot(2350, obj, [safeObj]() {
                            if (!safeObj) return;
                            QMetaObject::invokeMethod(safeObj, "applyMoodRainTest", Qt::DirectConnection);
                        });
                    }
                    if (testCinemaMode) {
                        QTimer::singleShot(2400, obj, [safeObj]() {
                            if (!safeObj) return;
                            QMetaObject::invokeMethod(safeObj, "applyCinemaTest", Qt::DirectConnection);
                        });
                    }
                    if (testLyricPoster) {
                        QTimer::singleShot(2420, obj, [safeObj]() {
                            if (!safeObj) return;
                            QMetaObject::invokeMethod(safeObj, "applyPosterTest", Qt::DirectConnection);
                        });
                    }
                    if (testQuickTour) {
                        QTimer::singleShot(2420, obj, [safeObj]() {
                            if (!safeObj) return;
                            QMetaObject::invokeMethod(safeObj, "applyQuickTourTest", Qt::DirectConnection);
                        });
                    }
                    if (testPause) {
                        QTimer::singleShot(2500, obj, [safeObj]() {
                            if (!safeObj) return;
                            QMetaObject::invokeMethod(safeObj, "applyPauseTestState",
                                Qt::DirectConnection);
                        });
                    }
                    QTimer::singleShot(3800, obj, [safeObj, screenshotPath, testMiniDock, testDesktopLyrics]() {
                        if (!safeObj) {
                            QCoreApplication::exit(1);
                            return;
                        }
                        if (!testMiniDock && !testDesktopLyrics) {
                            if (auto win = qobject_cast<QQuickWindow*>(safeObj.data())) {
                                QImage img = win->grabWindow();
                                bool saved = img.save(screenshotPath);
                                qDebug() << "DIRECT_WIN_GRAB_SAVED:" << screenshotPath << saved;
                            }
                        }
                        bool ok = QMetaObject::invokeMethod(safeObj, "captureToImage",
                            Qt::DirectConnection,
                            Q_ARG(QVariant, screenshotPath));
                        fprintf(stderr, "invokeMethod captureToImage returned: %d\n", ok ? 1 : 0);
                        fflush(stderr);
                        QTimer::singleShot(1200, []() {
                            QCoreApplication::quit();
                        });
                    });
                }
            }
        },
        Qt::QueuedConnection);
    engine.load(url);

    return app.exec();
}
