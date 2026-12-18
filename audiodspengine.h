#ifndef AUDIODSPENGINE_H
#define AUDIODSPENGINE_H

#include <QObject>
#include <QVector>
#include <QList>
#include <QVariantList>
#include <QTimer>
#include <QAudioBuffer>
#include <QAudioBufferOutput>
#include <QAudioDevice>
#include <QAudioSink>
#include <QAudioFormat>
#include <QIODevice>
#include <QMediaDevices>
#include <QMediaPlayer>
#include <QPointer>
#include <QThread>
#include <QtMath>
#include <QtQml/qqmlregistration.h>
#include <atomic>
#include <cmath>
#include <mutex>
#include <vector>

class DspAudioWorker;

class AudioDspEngine : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_UNCREATABLE("AudioDspEngine is provided by MusicLoader")

    // 32-Band FFT Frequency Amplitudes (Normalized 0.0 to 1.0)
    Q_PROPERTY(QList<float> bands READ bands NOTIFY spectrumUpdated)

    // 32-Band Peak Hold Positions (Gravity drop dots, 0.0 to 1.0)
    Q_PROPERTY(QList<float> peakBands READ peakBands NOTIFY spectrumUpdated)

    // Real-time Sub/Kick Bass Energy Level (0.0 to 1.0) - drives turntable ambient glow
    Q_PROPERTY(qreal bassEnergy READ bassEnergy NOTIFY spectrumUpdated)

    // Real-time Vocal/Mid Energy Level (0.0 to 1.0)
    Q_PROPERTY(qreal midEnergy READ midEnergy NOTIFY spectrumUpdated)

    // Real-time Treble/Shimmer Energy Level (0.0 to 1.0)
    Q_PROPERTY(qreal trebleEnergy READ trebleEnergy NOTIFY spectrumUpdated)

    // Left Channel Analog VU Meter Value (0.0 to 1.2, calibrated -20dB to +3dB)
    Q_PROPERTY(qreal vuLeft READ vuLeft NOTIFY spectrumUpdated)

    // Right Channel Analog VU Meter Value (0.0 to 1.2, calibrated -20dB to +3dB)
    Q_PROPERTY(qreal vuRight READ vuRight NOTIFY spectrumUpdated)

    // Real-time Overall RMS Energy Level (0.0 to 1.0)
    Q_PROPERTY(qreal rmsEnergy READ rmsEnergy NOTIFY spectrumUpdated)

    // Dynamic Range / Crest Factor in dB (Peak vs RMS)
    Q_PROPERTY(qreal crestFactorDb READ crestFactorDb NOTIFY spectrumUpdated)

    // Transient Kick Drum Hit Flag
    Q_PROPERTY(bool isKickHit READ isKickHit NOTIFY spectrumUpdated)

    // Peak Clipping Indicator (> 0dB)
    Q_PROPERTY(bool isClipping READ isClipping NOTIFY spectrumUpdated)

    // Active Visualizer Mode: 0 = Off/Minimal, 1 = Cyberpunk Spectrum, 2 = McIntosh Dual VU
    Q_PROPERTY(int visualizerMode READ visualizerMode WRITE setVisualizerMode NOTIFY visualizerModeChanged)

    // Master DSP Enable Switch
    Q_PROPERTY(bool enabled READ isEnabled WRITE setEnabled NOTIFY enabledChanged)

    // --- TRI-DRIVE MOTOR DYNAMICS (Technics Direct-Drive, Thorens Belt-Drive, Clearaudio Mag-Lev) ---
    Q_PROPERTY(int motorMode READ motorMode WRITE setMotorMode NOTIFY motorModeChanged)
    Q_PROPERTY(qreal nominalRpm READ nominalRpm WRITE setNominalRpm NOTIFY nominalRpmChanged)
    Q_PROPERTY(bool rpm45Mode READ rpm45Mode WRITE setRpm45Mode NOTIFY nominalRpmChanged)
    Q_PROPERTY(qreal currentRpm READ currentRpm NOTIFY motorDynamicsUpdated)
    Q_PROPERTY(qreal motorSpeedRatio READ motorSpeedRatio NOTIFY motorDynamicsUpdated)
    Q_PROPERTY(qreal wowFlutterFactor READ wowFlutterFactor NOTIFY motorDynamicsUpdated)

    // --- ABBEY ROAD ANALOG MASTERING CHAIN ---
    Q_PROPERTY(bool riaaMode READ riaaMode WRITE setRiaaMode NOTIFY riaaModeChanged)
    Q_PROPERTY(int cartridgeType READ cartridgeType WRITE setCartridgeType NOTIFY cartridgeTypeChanged)
    Q_PROPERTY(qreal tubeWarmth READ tubeWarmth WRITE setTubeWarmth NOTIFY tubeWarmthChanged)
    Q_PROPERTY(qreal vinylCrackle READ vinylCrackle WRITE setVinylCrackle NOTIFY vinylCrackleChanged)
    Q_PROPERTY(int tapeMode READ tapeMode WRITE setTapeMode NOTIFY tapeModeChanged)
    Q_PROPERTY(bool tapeDolbyB READ tapeDolbyB WRITE setTapeDolbyB NOTIFY tapeDolbyBChanged)
    Q_PROPERTY(bool tapeFoleyEnabled READ tapeFoleyEnabled WRITE setTapeFoleyEnabled NOTIFY tapeFoleyEnabledChanged)
    Q_PROPERTY(int tapeIpsMode READ tapeIpsMode WRITE setTapeIpsMode NOTIFY tapeIpsModeChanged)
    Q_PROPERTY(qreal tapeWear READ tapeWear WRITE setTapeWear NOTIFY tapeWearChanged)
    Q_PROPERTY(qreal ambientRainLevel READ ambientRainLevel WRITE setAmbientRainLevel NOTIFY ambientLevelsChanged)
    Q_PROPERTY(qreal ambientCafeLevel READ ambientCafeLevel WRITE setAmbientCafeLevel NOTIFY ambientLevelsChanged)
    Q_PROPERTY(qreal ambientFireplaceLevel READ ambientFireplaceLevel WRITE setAmbientFireplaceLevel NOTIFY ambientLevelsChanged)

    // --- REAL-TIME STEREO REVERB & SOUND LAB CONTOUR ---
    Q_PROPERTY(qreal reverbLevel READ reverbLevel WRITE setReverbLevel NOTIFY reverbChanged)
    Q_PROPERTY(qreal reverbRoomSize READ reverbRoomSize WRITE setReverbRoomSize NOTIFY reverbChanged)
    Q_PROPERTY(int soundColorMode READ soundColorMode WRITE setSoundColorMode NOTIFY soundColorModeChanged)

    // --- 3D NEEDLE CUEING & KINEMATICS ---
    Q_PROPERTY(qreal needleElevationZ READ needleElevationZ WRITE setNeedleElevationZ NOTIFY needleElevationZChanged)
    Q_PROPERTY(bool isNeedleTouching READ isNeedleTouching NOTIFY needleElevationZChanged)
    Q_PROPERTY(qreal needlePickupGain READ needlePickupGain NOTIFY needlePickupChanged)
    Q_PROPERTY(bool cueEngaged READ isCueEngaged WRITE setCueEngaged NOTIFY cueEngagedChanged)
    Q_PROPERTY(bool stylusCamActive READ stylusCamActive WRITE setStylusCamActive NOTIFY stylusCamActiveChanged)

    // --- DJ KINETIC SCRATCH ENGINE ---
    Q_PROPERTY(bool isScratching READ isScratching NOTIFY scratchStateChanged)
    Q_PROPERTY(qreal scratchVelocity READ scratchVelocity NOTIFY scratchStateChanged)

    // --- 5-BAND PARAMETRIC BIQUAD EQUALIZER (60Hz, 230Hz, 910Hz, 3.6kHz, 14kHz) ---
    Q_PROPERTY(QList<qreal> eqGains READ eqGains NOTIFY eqGainsChanged)
    Q_PROPERTY(int eqPresetIndex READ eqPresetIndex WRITE setEqPresetIndex NOTIFY eqPresetIndexChanged)

    // --- APPLE MUSIC SING REAL-TIME VOCAL ATTENUATION & LOUDNESS NORMALIZATION ---
    Q_PROPERTY(qreal vocalRemovalLevel READ vocalRemovalLevel WRITE setVocalRemovalLevel NOTIFY vocalRemovalLevelChanged)
    Q_PROPERTY(bool loudnessNormalization READ loudnessNormalization WRITE setLoudnessNormalization NOTIFY loudnessNormalizationChanged)
    Q_PROPERTY(qreal normalizationGainDb READ normalizationGainDb NOTIFY spectrumUpdated)
    Q_PROPERTY(QString motorModeName READ motorModeName NOTIFY motorModeChanged)
    Q_PROPERTY(bool masterRoutingActive READ isMasterRoutingActive NOTIFY masterRoutingActiveChanged)

    // --- SMART AUTOMIX DJ CROSSOVER & FILTER SWEEP ---
    Q_PROPERTY(bool autoMixCrossoverActive READ autoMixCrossoverActive NOTIFY autoMixCrossoverChanged)
    Q_PROPERTY(double autoMixPhase READ autoMixPhase NOTIFY autoMixCrossoverChanged)
    Q_PROPERTY(double autoMixHpCutoffHz READ autoMixHpCutoffHz NOTIFY autoMixCrossoverChanged)
    Q_PROPERTY(double outAutoMixHpCutoffHz READ outAutoMixHpCutoffHz NOTIFY autoMixCrossoverChanged)
    Q_PROPERTY(bool keylockEnabled READ keylockEnabled WRITE setKeylockEnabled NOTIFY keylockEnabledChanged)

    // --- REAL-PCM STEREO PHASE CORRELATION & OSCILLOSCOPE ---
    Q_PROPERTY(qreal stereoCorrelation READ stereoCorrelation NOTIFY spectrumUpdated)
    Q_PROPERTY(qreal truePeakDb READ truePeakDb NOTIFY spectrumUpdated)
    Q_PROPERTY(qreal momentaryLufs READ momentaryLufs NOTIFY spectrumUpdated)

public:
    static constexpr int FFT_SIZE = 1024;
    static constexpr int NUM_BANDS = 32;
    static constexpr int NUM_EQ_BANDS = 5;
    static constexpr int RING_BUFFER_SIZE = 131072; // ~3.0s circular scrub & FFT history buffer at 44.1kHz
    static constexpr int SCOPE_RING_SIZE = 2048; // Real stereo L/R lock-free scope buffer

    explicit AudioDspEngine(QObject *parent = nullptr);
    ~AudioDspEngine() override;

    // Attach to player audio buffer output
    void attachToPlayer(QMediaPlayer *player);
    void attachOutgoingPlayer(QMediaPlayer *fadePlayer);

    QList<float> bands() const;
    QList<float> peakBands() const;
    qreal bassEnergy() const { return m_bassEnergy; }
    qreal midEnergy() const { return m_midEnergy; }
    qreal trebleEnergy() const { return m_trebleEnergy; }
    qreal rmsEnergy() const { return m_rmsEnergy; }
    qreal crestFactorDb() const { return m_crestFactorDb; }
    bool isKickHit() const { return m_isKickHit; }
    qreal vuLeft() const { return m_vuLeft; }
    qreal vuRight() const { return m_vuRight; }
    bool isClipping() const { return m_isClipping; }

    int visualizerMode() const { return m_visualizerMode; }
    void setVisualizerMode(int mode);

    bool isEnabled() const { return m_enabled.load(std::memory_order_relaxed); }
    void setEnabled(bool enabled);

    int motorMode() const { return m_motorMode; }
    void setMotorMode(int mode);

    qreal nominalRpm() const { return m_nominalRpm; }
    void setNominalRpm(qreal rpm);
    bool rpm45Mode() const { return m_nominalRpm > 39.0; }
    void setRpm45Mode(bool enabled) { setNominalRpm(enabled ? 45.0 : 33.3333); }

    qreal currentRpm() const { return m_currentRpm; }
    qreal motorSpeedRatio() const { return m_motorSpeedRatio.load(std::memory_order_relaxed); }
    qreal wowFlutterFactor() const { return m_wowFlutterFactor; }

    bool riaaMode() const { return m_riaaMode.load(std::memory_order_relaxed); }
    void setRiaaMode(bool enabled);

    int cartridgeType() const { return m_cartridgeType.load(std::memory_order_relaxed); }
    Q_INVOKABLE void setCartridgeType(int type);
    Q_INVOKABLE void cycleCartridgeMode();

    qreal tubeWarmth() const { return m_tubeWarmth.load(std::memory_order_relaxed); }
    void setTubeWarmth(qreal warmth);

    qreal vinylCrackle() const { return m_vinylCrackle.load(std::memory_order_relaxed); }
    void setVinylCrackle(qreal level);
    int tapeMode() const { return m_tapeMode.load(std::memory_order_relaxed); }
    Q_INVOKABLE void setTapeMode(int mode);
    bool tapeDolbyB() const { return m_tapeDolbyB.load(std::memory_order_relaxed); }
    Q_INVOKABLE void setTapeDolbyB(bool enabled);
    bool tapeFoleyEnabled() const { return m_tapeFoleyEnabled.load(std::memory_order_relaxed); }
    Q_INVOKABLE void setTapeFoleyEnabled(bool enabled);
    int tapeIpsMode() const { return m_tapeIpsMode.load(std::memory_order_relaxed); }
    Q_INVOKABLE void setTapeIpsMode(int ipsMode);
    qreal tapeWear() const { return static_cast<qreal>(m_tapeWear.load(std::memory_order_relaxed)); }
    Q_INVOKABLE void setTapeWear(qreal wear);
    Q_INVOKABLE void setTapeShuttleDir(int dir);
    Q_INVOKABLE void playTapeMechanicalSound(int kind);
    static void synthesizeTapeFoleyFrame(int kind, int pos, int total, float sampleRate,
                                         float &noiseLp, float &phaseA, float &phaseB,
                                         uint32_t &rng, float &outL, float &outR);
    qreal ambientRainLevel() const { return static_cast<qreal>(m_rainLevel.load(std::memory_order_relaxed)); }
    Q_INVOKABLE void setAmbientRainLevel(qreal level);
    qreal ambientCafeLevel() const { return static_cast<qreal>(m_cafeLevel.load(std::memory_order_relaxed)); }
    Q_INVOKABLE void setAmbientCafeLevel(qreal level);
    qreal ambientFireplaceLevel() const { return static_cast<qreal>(m_fireplaceLevel.load(std::memory_order_relaxed)); }
    Q_INVOKABLE void setAmbientFireplaceLevel(qreal level);
    qreal reverbLevel() const { return static_cast<qreal>(m_reverbLevel.load(std::memory_order_relaxed)); }
    Q_INVOKABLE void setReverbLevel(qreal level);
    qreal reverbRoomSize() const { return static_cast<qreal>(m_reverbRoomSize.load(std::memory_order_relaxed)); }
    Q_INVOKABLE void setReverbRoomSize(qreal size);
    int soundColorMode() const { return m_soundColorMode.load(std::memory_order_relaxed); }
    Q_INVOKABLE void setSoundColorMode(int mode);

    qreal needleElevationZ() const { return m_needleElevationZ; }
    void setNeedleElevationZ(qreal z);

    bool isNeedleTouching() const { return m_isNeedleTouching.load(std::memory_order_relaxed); }
    qreal needlePickupGain() const { return static_cast<qreal>(m_needlePickupGain.load(std::memory_order_relaxed)); }
    bool isCueEngaged() const { return m_cueEngaged; }
    Q_INVOKABLE void setCueEngaged(bool engaged);
    Q_INVOKABLE void playStylusTransient(bool landing);

    bool stylusCamActive() const { return m_stylusCamActive; }
    void setStylusCamActive(bool active);

    bool isScratching() const { return m_isScratching.load(std::memory_order_relaxed); }
    qreal scratchVelocity() const { return m_scratchVelocity.load(std::memory_order_relaxed); }

    QList<qreal> eqGains() const;
    int eqPresetIndex() const { return m_eqPresetIndex; }
    void setEqPresetIndex(int index);

    Q_INVOKABLE void setEqBandGain(int bandIndex, qreal gainDb);
    Q_INVOKABLE void setEqGains(const QList<qreal> &gainsDb);
    Q_INVOKABLE void applyEqPreset(int presetIndex);
    Q_INVOKABLE void resetEq();

    qreal vocalRemovalLevel() const { return m_vocalRemovalLevel.load(std::memory_order_relaxed); }
    Q_INVOKABLE void setVocalRemovalLevel(qreal level);

    bool loudnessNormalization() const { return m_loudnessNormalization.load(std::memory_order_relaxed); }
    Q_INVOKABLE void setLoudnessNormalization(bool enabled);
    qreal normalizationGainDb() const { return m_normalizationGainDb.load(std::memory_order_relaxed); }
    Q_INVOKABLE QString motorModeName() const;
    bool isMasterRoutingActive() const { return m_dspRoutingActive.load(std::memory_order_relaxed); }
    int outputLatencyMs() const { return m_dspRoutingActive.load(std::memory_order_relaxed) ? m_outputLatencyMs.load(std::memory_order_relaxed) : 0; }

    bool autoMixCrossoverActive() const { return m_autoMixCrossoverActive.load(std::memory_order_relaxed); }
    double autoMixPhase() const { return m_autoMixPhase.load(std::memory_order_relaxed); }
    double autoMixHpCutoffHz() const { return m_autoMixHpCutoffHz.load(std::memory_order_relaxed); }
    double outAutoMixHpCutoffHz() const { return m_outAutoMixHpCutoffHz.load(std::memory_order_relaxed); }
    bool keylockEnabled() const { return m_keylockEnabled.load(std::memory_order_relaxed); }
    Q_INVOKABLE void setKeylockEnabled(bool enabled);
    Q_INVOKABLE void setAutoMixTransitionState(bool active, double phase01, int filterStyle = 0);
    void setDualDeckCrossfadeState(bool active, qreal incomingGain, qreal outgoingGain);
    void clearOutgoingDeckFifo();
    void notifyPlaybackRateChanged(qreal rate);

    void setMasterVolume(qreal volume, bool muted);
    void setInputReplayGain(float linear);
    bool willRouteThroughDsp() const { return m_enabled.load(std::memory_order_relaxed) && isAudibleDspActive(); }
    void setNeedleSyncEnabled(bool enabled) { m_needleSyncEnabled.store(enabled, std::memory_order_relaxed); }
    void setAudioOutputDevice(const QAudioDevice &device);
    void flushMasterDspSink();

    Q_INVOKABLE void triggerBackspin(qreal initialRps = -4.0);
    Q_INVOKABLE void updateScratchVelocity(qreal deltaAngleDeg, qreal dtSec);
    Q_INVOKABLE void stopScratch();
    Q_INVOKABLE QVariantList readRecentWaveformSamples(int count = 64, int stride = 1) const;
    Q_INVOKABLE QVariantList readStereoScopeSamples(int count = 256, int stride = 2) const;
    int copyStereoScopeSamples(float *outL, float *outR, int count, int stride = 2) const;
    qreal stereoCorrelation() const { return static_cast<qreal>(m_stereoCorrelation.load(std::memory_order_relaxed)); }
    qreal truePeakDb() const { return m_truePeakDb; }
    qreal momentaryLufs() const { return m_momentaryLufs; }

    // QML Invokable DSP Diagnostics (Runs mathematical test suite TC-DSP-01..08)
    Q_INVOKABLE bool runDspDiagnostics();
    Q_INVOKABLE bool runHyperAnalogDiagnostics();
    Q_INVOKABLE int dspTimerIntervalMs() const { return m_dspTimer ? m_dspTimer->interval() : 0; }

public slots:
    void handleAudioBuffer(const QAudioBuffer &buffer);
    void handleOutgoingAudioBuffer(const QAudioBuffer &buffer);
    void resetLevels();

signals:
    void spectrumUpdated();
    void visualizerModeChanged(int mode);
    void enabledChanged(bool enabled);
    void diagnosticsCompleted(bool passed, const QString &report);

    void motorModeChanged(int mode);
    void nominalRpmChanged(qreal rpm);
    void motorDynamicsUpdated();
    void riaaModeChanged(bool enabled);
    void cartridgeTypeChanged(int type);
    void tubeWarmthChanged(qreal warmth);
    void vinylCrackleChanged(qreal level);
    void tapeModeChanged(int mode);
    void tapeDolbyBChanged(bool enabled);
    void tapeFoleyEnabledChanged(bool enabled);
    void tapeIpsModeChanged(int ipsMode);
    void tapeWearChanged(qreal wear);
    void ambientLevelsChanged();
    void needleElevationZChanged();
    void needlePickupChanged();
    void cueEngagedChanged();
    void stylusCamActiveChanged(bool active);
    void scratchStateChanged();
    void needleTouchdownTriggered();
    void backspinTriggered(qreal velocity);
    void eqGainsChanged();
    void eqPresetIndexChanged();
    void vocalRemovalLevelChanged();
    void loudnessNormalizationChanged();
    void masterRoutingActiveChanged(bool active);
    void autoMixCrossoverChanged();
    void keylockEnabledChanged(bool enabled);
    void reverbChanged();
    void soundColorModeChanged();

private slots:
    void processDspFrame();
    void onAudioRoutingChanged(bool active);

private:
    friend class DspAudioWorker;
    struct Complex {
        float r;
        float i;
    };

    // Direct Form II Transposed Biquad IIR Filter (RBJ Audio EQ Cookbook)
    struct BiquadFilter {
        float b0 = 1.0f, b1 = 0.0f, b2 = 0.0f;
        float a1 = 0.0f, a2 = 0.0f;
        float z1 = 0.0f, z2 = 0.0f;

        inline float process(float x) {
            float y = b0 * x + z1;
            z1 = b1 * x - a1 * y + z2;
            z2 = b2 * x - a2 * y;
            if (std::fabs(z1) < 1e-20f) z1 = 0.0f;
            if (std::fabs(z2) < 1e-20f) z2 = 0.0f;
            return y;
        }
        inline void resetState() {
            z1 = 0.0f;
            z2 = 0.0f;
        }
    };

    // Self-contained Stereo WSOLA Phase-Coherent Time-Stretcher (Keylock)
    struct StereoWsolaProcessor {
        static constexpr int kWinSize = 1024;
        static constexpr int kSynthHop = 512;
        static constexpr int kSearchRadius = 192;

        std::vector<float> hann;
        std::vector<float> inBufL;
        std::vector<float> inBufR;
        std::vector<float> olaTailL;
        std::vector<float> olaTailR;
        std::vector<float> prevTailMono;
        double analysisPos = 0.0;
        bool hasPrevTail = false;

        StereoWsolaProcessor();
        void reset();
        void process(const std::vector<float> &inL,
                     const std::vector<float> &inR,
                     double tempoRatio,
                     std::vector<float> &outL,
                     std::vector<float> &outR);
    };

    QAudioBufferOutput *m_bufferOutput = nullptr;
    QAudioBufferOutput *m_outBufferOutput = nullptr;
    QPointer<QMediaPlayer> m_player;
    QPointer<QMediaPlayer> m_fadePlayer;
    QTimer *m_dspTimer = nullptr;
    QThread *m_audioThread = nullptr;
    DspAudioWorker *m_audioWorker = nullptr;
    QAudioDevice m_outputDevice;

    std::atomic<bool> m_shuttingDown{false};
    std::atomic<int> m_inFlightBuffers{0};
    std::atomic<bool> m_playerPlaying{false};
    std::atomic<double> m_cachedPlaybackRate{1.0};
    mutable std::mutex m_dspStateMutex;

    // Lock-Free SPSC Ring Buffer
    float m_ringBuffer[RING_BUFFER_SIZE];
    std::atomic<size_t> m_writeHead{0};

    // Stereo L/R Lock-Free Oscilloscope & Goniometer Ring Buffer
    float m_scopeRingL[SCOPE_RING_SIZE]{};
    float m_scopeRingR[SCOPE_RING_SIZE]{};
    std::atomic<size_t> m_scopeWriteHead{0};
    std::atomic<float> m_stereoCorrelation{1.0f};
    void pushStereoScopeSample(float l, float r);
    float computeWindowCorrelation(int sampleCount = 256) const;

    // Precomputed FFT Tables & Windows
    int m_bitReversal[FFT_SIZE];
    float m_hannWindow[FFT_SIZE];
    Complex m_twiddles[FFT_SIZE / 2];

    // Band bin boundaries
    int m_bandStartBin[NUM_BANDS];
    int m_bandEndBin[NUM_BANDS];

    // Filter state
    float m_currentBands[NUM_BANDS];
    float m_peakBands[NUM_BANDS];
    int m_peakHoldTimers[NUM_BANDS];

    qreal m_bassEnergy = 0.0;
    qreal m_midEnergy = 0.0;
    qreal m_trebleEnergy = 0.0;
    qreal m_rmsEnergy = 0.0;
    qreal m_crestFactorDb = 12.0;
    bool m_isKickHit = false;
    qreal m_prevBassEnergy = 0.0;

    // Instantaneous RMS & Peak from incoming/processed audio stream
    std::atomic<float> m_rawRmsLeft{0.0f};
    std::atomic<float> m_rawRmsRight{0.0f};
    std::atomic<float> m_rawPeakInstant{0.0f};
    std::atomic<float> m_inputReplayGain{1.0f};
    qreal m_truePeakDb = -60.0;
    qreal m_momentaryLufs = -60.0;
    float m_lufsMeanSq = 0.0f;

    // VU Needle Ballistics (Mechanical spring & damping model)
    qreal m_vuLeft = 0.0;
    qreal m_vuLeftVelocity = 0.0;
    qreal m_vuRight = 0.0;
    qreal m_vuRightVelocity = 0.0;
    bool m_isClipping = false;

    int m_visualizerMode = 1; // Default to Spectrum
    std::atomic<bool> m_enabled{true};
    std::atomic<qint64> m_lastBufferTimestamp{0};

    // Tri-Drive Motor Dynamics State
    int m_motorMode = 0; // 0 = Direct, 1 = Belt, 2 = Mag-Lev
    qreal m_nominalRpm = 33.3333; // 33.3333 LP / 45.0 Single RPM selector
    std::atomic<qreal> m_motorSpeedRatio{0.0};
    qreal m_currentRpm = 0.0;
    qreal m_targetSpeedRatio = 0.0;
    qreal m_wowFlutterFactor = 1.0;
    float m_wowFlutterPhase = 0.0f;

    // Abbey Road Mastering State
    std::atomic<bool> m_riaaMode{false}; // Studio clean default; user-toggleable
    std::atomic<int> m_cartridgeType{0}; // 0 = AUTO (Album-Sync Bit-Exact), 1 = WARM (2M Red), 2 = WIDE (MC Shibata 3D), 3 = CLUB (Concorde DJ)
    std::atomic<qreal> m_tubeWarmth{0.0}; // Studio clean default; toggled by TUBE button
    std::atomic<qreal> m_vinylCrackle{0.0}; // Studio clean default; micro-crackle disabled until enabled
    std::atomic<int> m_tapeMode{0}; // 0 = Direct, 1 = Type I Ferric, 2 = Type II CrO2, 3 = Type IV Metal
    std::atomic<bool> m_tapeDolbyB{false};
    std::atomic<bool> m_tapeFoleyEnabled{true};
    std::atomic<int> m_tapeIpsMode{0}; // 0 = C-90 (1.875 IPS), 1 = Studer 7.5 IPS, 2 = Studer 15 IPS
    std::atomic<float> m_tapeWear{0.50f}; // 0.15 = Mint, 0.50 = Warm, 0.90 = Worn
    std::atomic<int> m_tapeShuttleDir{0}; // -1 = REW, 0 = Normal, +1 = FF

    // 3D Needle Cueing State
    qreal m_needleElevationZ = 1.0; // 1.0 = resting/lifted, 0.0 = touching
    std::atomic<bool> m_isNeedleTouching{false};
    std::atomic<float> m_needlePickupGain{0.0f};
    bool m_cueEngaged = false;
    bool m_stylusCamActive = false;

    // DJ Scratch State
    std::atomic<bool> m_isScratching{false};
    std::atomic<qreal> m_scratchVelocity{0.0};
    std::atomic<qreal> m_backspinVelocity{0.0};

    // 5-Band Parametric Biquad Equalizer State (60Hz, 230Hz, 910Hz, 3600Hz, 14000Hz)
    std::atomic<float> m_eqGainsDb[NUM_EQ_BANDS]{};
    int m_eqPresetIndex = 0;
    float m_sampleRate = 44100.0f;
    std::atomic<float> m_atomicSampleRate{44100.0f};
    std::atomic<bool> m_needleSyncEnabled{true};
    QTimer *m_settingsSaveTimer = nullptr;
    bool m_dirtyEqSettings = false;
    bool m_dirtyAmbientSettings = false;
    bool m_dirtyAnalogSettings = false;
    void scheduleSaveSettings(bool eqDirty, bool ambientDirty, bool analogDirty);
    void flushPendingSettingsSaves();
    BiquadFilter m_eqFiltersL[NUM_EQ_BANDS];
    BiquadFilter m_eqFiltersR[NUM_EQ_BANDS];

    void updateEqFiltersLocked();
    void updateVocalFiltersLocked();
    void updateAnalogMasteringFiltersLocked();
    void updateEqFilters();
    void loadEqSettings();
    void saveEqSettings();
    void updateVocalFilters();
    void updateAnalogMasteringFilters();
    void updateTapeFiltersLocked();
    void applyAnalogTapeStageLocked(float &left, float &right);
    void syncRoutingStateOnGuiThread();
    void processStereoDspSample(float &left, float &right, float normGainOverride = -1.0f);
    void processDualDeckMasterSampleLocked(float inL, float inR, float outL, float outR, float &left, float &right, float normGainOverride);
    bool isAudibleDspActive() const;
    static float softLimitSample(float x);
    static void resampleStereoHermiteChunk(const std::vector<float> &inL,
                                           const std::vector<float> &inR,
                                           double srcStep,
                                           std::vector<float> &stateBufL,
                                           std::vector<float> &stateBufR,
                                           double &readPos,
                                           std::vector<float> &outL,
                                           std::vector<float> &outR);

    std::atomic<float> m_masterVolume{0.35f};
    std::atomic<bool> m_masterMuted{false};
    std::atomic<bool> m_dspRoutingActive{false};
    std::atomic<int> m_outputLatencyMs{0};

    // Apple Music Sing Complementary Zero-Phase LR4 Vocal Isolation + Reverb Side Damping
    std::atomic<qreal> m_vocalRemovalLevel{0.0};
    BiquadFilter m_vocalSubLp1;
    BiquadFilter m_vocalSubLp2;
    float m_vocalSideLpAlpha = 0.45f;
    float m_vocalSideHpAlpha = 0.035f;
    float m_sideVocalLpState = 0.0f;
    float m_sideVocalHpState = 0.0f;
    float m_vocalMidEnv = 0.0f;
    float m_vocalSideEnv = 0.0f;
    void applyZeroPhaseVocalCancellation(float &left, float &right, float vocalCut);

    // Smart AutoMix DJ Bass-Swap High-Pass & Air Shimmer Crossover (Symmetric Dual-Deck)
    std::atomic<bool> m_autoMixCrossoverActive{false};
    std::atomic<double> m_autoMixPhase{0.0};
    std::atomic<double> m_autoMixHpCutoffHz{20.0};
    std::atomic<double> m_outAutoMixHpCutoffHz{20.0};
    std::atomic<int> m_autoMixFilterStyle{0};
    BiquadFilter m_autoMixHpL;
    BiquadFilter m_autoMixHpR;
    BiquadFilter m_outAutoMixHpL;
    BiquadFilter m_outAutoMixHpR;
    BiquadFilter m_autoMixAirL;
    BiquadFilter m_autoMixAirR;
    float m_autoMixAppliedCutoffHz = 20.0f;
    float m_outAutoMixAppliedCutoffHz = 20.0f;
    int m_autoMixAppliedStyle = -1;
    float m_clubMonoAlpha = 0.01695f;
    void updateAutoMixFiltersLocked();

    // True Dual-Deck 32f PCM Mixer & WSOLA Keylock State
    std::atomic<bool> m_keylockEnabled{true};
    std::atomic<bool> m_dualDeckMixActive{false};
    std::atomic<float> m_dualDeckInGain{1.0f};
    std::atomic<float> m_dualDeckOutGain{0.0f};
    std::atomic<double> m_outCachedPlaybackRate{1.0};
    std::mutex m_outDeckMutex;
    std::vector<float> m_outDeckFifoL;
    std::vector<float> m_outDeckFifoR;
    double m_outResampPos = 0.0;
    float m_outPrevTailL = 0.0f;
    float m_outPrevTailR = 0.0f;
    bool m_hasOutPrevTail = false;

    // Abbey Road Time-Domain Analog Mastering Filters & Vinyl Crackle State
    BiquadFilter m_riaaFilterL;
    BiquadFilter m_riaaFilterR;
    BiquadFilter m_cartridgeFilterL;
    BiquadFilter m_cartridgeFilterR;
    BiquadFilter m_cartridgeToneL;
    BiquadFilter m_cartridgeToneR;
    float m_cartWarmDcL = 0.0f;
    float m_cartWarmDcR = 0.0f;
    float m_cartSideLowState = 0.0f;
    BiquadFilter m_tapePreEmphL;
    BiquadFilter m_tapePreEmphR;
    BiquadFilter m_tapeWarmthL;
    BiquadFilter m_tapeWarmthR;
    BiquadFilter m_tapePresenceL;
    BiquadFilter m_tapePresenceR;
    BiquadFilter m_tapeHfLpL;
    BiquadFilter m_tapeHfLpR;
    uint32_t m_tapeRng = 0x51F15E2Du;
    float m_tapeHissLpL = 0.0f;
    float m_tapeHissLpR = 0.0f;
    // Jiles-Atherton 2x oversampled magnetic hysteresis states
    float m_hystML = 0.0f;
    float m_hystMR = 0.0f;
    float m_hystPrevHL = 0.0f;
    float m_hystPrevHR = 0.0f;
    float m_hystDcL = 0.0f;
    float m_hystDcR = 0.0f;
    // Fractional delay line for Wow, Flutter & Stereo Azimuth Drift
    static constexpr int kTapeDelaySize = 2048;
    float m_tapeDelayL[kTapeDelaySize] = {0.0f};
    float m_tapeDelayR[kTapeDelaySize] = {0.0f};
    int m_tapeDelayWrite = 0;
    float m_wowPhase1 = 0.0f;
    float m_wowPhase2 = 0.0f;
    float m_flutterPhase1 = 0.0f;
    float m_flutterPhase2 = 0.0f;
    float m_azimuthPhase = 0.0f;
    float m_flutterNoiseLp = 0.0f;
    // Stereo crosstalk & Dynamic Sliding-Band Dolby B states
    float m_crosstalkLpL = 0.0f;
    float m_crosstalkLpR = 0.0f;
    float m_dolbyLpL = 0.0f;
    float m_dolbyLpR = 0.0f;
    float m_dolbyEnvL = 0.0f;
    float m_dolbyEnvR = 0.0f;
    float m_humPhase = 0.0f;
    float m_crackleState = 0.0f;
    uint32_t m_crackleRng = 0x9E3779B9u;
    float m_tubeDcL = 0.0f;
    float m_tubeDcR = 0.0f;

    // Procedural Real-Time Ambient Soundscapes (Rain, Cafe, Fireplace)
    std::atomic<float> m_rainLevel{0.0f};
    std::atomic<float> m_cafeLevel{0.0f};
    std::atomic<float> m_fireplaceLevel{0.0f};
    uint32_t m_ambientRngL = 0x13579BDFu;
    uint32_t m_ambientRngR = 0x2468ACE1u;
    float m_rainLpL = 0.0f;
    float m_rainLpR = 0.0f;
    float m_rainAirL = 0.0f;
    float m_rainAirR = 0.0f;
    float m_rainPrevNL = 0.0f;
    float m_rainPrevNR = 0.0f;
    float m_rainDropEnvL = 0.0f;
    float m_rainDropEnvR = 0.0f;
    float m_cafeLp1L = 0.0f;
    float m_cafeLp2L = 0.0f;
    float m_cafeLp1R = 0.0f;
    float m_cafeLp2R = 0.0f;
    float m_cafeLfoPhase = 0.0f;
    float m_cafeClinkEnv = 0.0f;
    float m_cafeClinkPhase = 0.0f;
    float m_fireRumble1L = 0.0f;
    float m_fireRumble2L = 0.0f;
    float m_fireRumble1R = 0.0f;
    float m_fireRumble2R = 0.0f;
    float m_firePopEnvL = 0.0f;
    float m_firePopEnvR = 0.0f;
    float m_fireLfoPhase = 0.0f;

    void renderAmbientStereoSample(float &ambL, float &ambR);
    void applyCartridgeStageLocked(float &left, float &right);

    // Real-Time Stereo Schroeder Reverb & Sound Lab Contour (Zero Heap Alloc in Audio Thread)
    std::atomic<float> m_reverbLevel{0.0f};
    std::atomic<float> m_reverbRoomSize{0.78f};
    std::atomic<int> m_soundColorMode{0}; // 0=Direct, 1=Lo-Fi Radio, 2=Car Sub-Cabin
    BiquadFilter m_soundColorAL;
    BiquadFilter m_soundColorAR;
    BiquadFilter m_soundColorBL;
    BiquadFilter m_soundColorBR;
    static constexpr int kRevCombMax = 2048;
    static constexpr int kRevApMax = 1024;
    float m_revCombBufL[4][kRevCombMax] = {};
    float m_revCombBufR[4][kRevCombMax] = {};
    int m_revCombIdxL[4] = {0};
    int m_revCombIdxR[4] = {0};
    float m_revCombStoreL[4] = {0.0f};
    float m_revCombStoreR[4] = {0.0f};
    float m_revApBufL[2][kRevApMax] = {};
    float m_revApBufR[2][kRevApMax] = {};
    int m_revApIdxL[2] = {0};
    int m_revApIdxR[2] = {0};
    void updateSoundColorFiltersLocked();
    void applySoundColorStageLocked(float &left, float &right);
    void resetReverbBuffersLocked();
    void applyReverbStageLocked(float &left, float &right);
    void loadAmbientSettings();
    void saveAmbientSettings();
    void loadAnalogSettings();
    void saveAnalogSettings();
    inline void ensureActiveDspRate() {
        if (m_dspTimer && m_dspTimer->interval() != 16) {
            m_dspTimer->setInterval(16);
        }
    }

    // Loudness Normalization (-14 LUFS Target AGC with Peak-Safe Headroom Ceiling)
    std::atomic<bool> m_loudnessNormalization{false}; // Bit-clean direct pass-through default
    float m_integratedRms = 0.20f;
    float m_trackPeakEnv = 0.85f;
    float m_normLinearGain = 1.0f;
    std::atomic<qreal> m_normalizationGainDb{0.0};

    void initFftTables();
    void initBandBins(float sampleRate = 44100.0f);
    void computeFft(Complex *data, int n);
    void pushSample(float sample);
    void decayVisualizerLevels();
    void updateMotorDynamics(bool isPlaying);
};

// Dedicated high-priority worker thread owning QAudioSink instances (isolated from GUI drag/resize stalls)
class DspAudioWorker : public QObject
{
    Q_OBJECT
public:
    static constexpr int kScratchTailMs = 350;
    explicit DspAudioWorker(AudioDspEngine *engine);
    ~DspAudioWorker() override;

    struct PcmChunk {
        std::vector<float> inL;
        std::vector<float> inR;
        int srcRate = 44100;
        float targetGain = 1.0f;
        double rateRatio = 1.0;
    };

    void enqueueMasterPcm(PcmChunk &&chunk);

public slots:
    void initOnAudioThread();
    void setOutputDevice(const QAudioDevice &device);
    void flushMasterSink();
    void stopMasterSink();
    void triggerMechanicalBurst(bool landing);
    void triggerTapeFoley(int kind);
    void kickScratchTimer();
    void shutdown();

private slots:
    void pumpAudio();

private:
    void ensureMasterSink(int sampleRate);
    void drainMasterFifo();
    void updateOutputLatency();
    void initScratchSink();
    void renderScratchAudio();

    AudioDspEngine *m_engine = nullptr;
    QTimer *m_pumpTimer = nullptr;
    QAudioDevice m_outputDevice;

    QAudioSink *m_masterSink = nullptr;
    QIODevice *m_masterDevice = nullptr;
    QByteArray m_masterFifo;
    qsizetype m_masterFifoOffset = 0;
    inline qsizetype masterFifoAvailable() const {
        return std::max<qsizetype>(0, m_masterFifo.size() - m_masterFifoOffset);
    }
    int m_sinkSampleRate = 44100;
    int m_sinkReqRate = 0;
    int m_sinkChannels = 2;
    QAudioFormat::SampleFormat m_sinkSampleFormat = QAudioFormat::Float;
    bool m_sinkIsFloat = false;
    bool m_sinkStarted = false;
    bool m_sinkNeedsFlush = false;
    int m_fadeInSamplesRemaining = 0;
    bool m_wasUnderrun = false;
    qint64 m_prefillStartMs = 0;
    float m_prevMasterGain = 0.0f;

    std::vector<float> m_resampBufL;
    std::vector<float> m_resampBufR;
    std::vector<float> m_wsolaOutL;
    std::vector<float> m_wsolaOutR;
    std::vector<float> m_resOutL;
    std::vector<float> m_resOutR;
    QByteArray m_outPcmScratch;
    QByteArray m_scratchPcmBuf;
    QByteArray m_scratchSilenceBuf;
    double m_resampReadPos = 0.0;
    bool m_wasResampling = false;
    AudioDspEngine::StereoWsolaProcessor m_wsola;
    bool m_wasWsola = false;

    std::mutex m_queueMutex;
    std::vector<PcmChunk> m_pendingChunks;
    std::atomic<bool> m_pumpWakeQueued{false};
    std::atomic<bool> m_shuttingDown{false};

    QAudioSink *m_scratchSink = nullptr;
    QIODevice *m_scratchDevice = nullptr;
    int m_scratchSampleRate = 48000;
    bool m_scratchIsFloat = true;
    int m_scratchTailFrames = 0;
    float m_scratchPhase = 0.0f;
    float m_scratchGain = 0.0f;
    double m_scrubReadHead = 0.0;
    double m_shuttleReadHead = 0.0;
    bool m_scratchWasActive = false;
    int m_mechBurstTotal = 0;
    int m_mechBurstPos = 0;
    bool m_mechBurstLanding = true;
    int m_tapeFoleyKind = -1;
    float m_mechNoiseLp = 0.0f;
    float m_foleyPhaseA = 0.0f;
    float m_foleyPhaseB = 0.0f;
    uint32_t m_foleyRng = 0x7A31C5E9u;
    AudioDspEngine::BiquadFilter m_scratchLpfL;
    AudioDspEngine::BiquadFilter m_scratchLpfR;
};

#endif // AUDIODSPENGINE_H
