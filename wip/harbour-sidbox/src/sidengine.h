#ifndef SIDENGINE_H
#define SIDENGINE_H

#include <QObject>
#include <QString>
#include <QMutex>
#include <atomic>
#include <thread>
#include "resid/sid.h"

struct pa_simple;   // PulseAudio simple API (opaque)

// Live SID dance/trance groove box. Voice 1 = drums, voice 2 = bass (plays the
// root of the current chord), voice 3 = lead (arpeggiates the current chord).
// Three chords (keys 4/5/6) form a chord set; the D-pad cycles chord sets.
// reSID generates the audio; a 16-step sequencer writes SID registers in real
// time. A dedicated audio thread renders PCM to PulseAudio (libpulse-simple);
// m_lock guards the SID + sequencer state shared with the GUI.
class SidEngine : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool playing READ playing NOTIFY playingChanged)
    Q_PROPERTY(int bpm READ bpm NOTIFY bpmChanged)
    Q_PROPERTY(int step READ step NOTIFY stepChanged)
    Q_PROPERTY(bool drums READ drums NOTIFY tracksChanged)
    Q_PROPERTY(bool bass READ bass NOTIFY tracksChanged)
    Q_PROPERTY(bool lead READ lead NOTIFY tracksChanged)
    Q_PROPERTY(int drumPattern READ drumPattern NOTIFY patternsChanged)
    Q_PROPERTY(int bassPattern READ bassPattern NOTIFY patternsChanged)
    Q_PROPERTY(int chord READ chord NOTIFY chordChanged)             // active chord 0..2
    Q_PROPERTY(int chordSet READ chordSet NOTIFY chordChanged)
    Q_PROPERTY(QString chordSetName READ chordSetName NOTIFY chordChanged)
    Q_PROPERTY(QString chordNames READ chordNames NOTIFY chordChanged) // "Am  F  G"
public:
    explicit SidEngine(QObject *parent = nullptr);
    ~SidEngine();

    bool playing() const { return m_playing; }
    int bpm() const { return m_bpm; }
    int step() const { return m_step; }
    bool drums() const { return m_active[0]; }
    bool bass() const { return m_active[1]; }
    bool lead() const { return m_active[2]; }
    int drumPattern() const { return m_pat[0]; }
    int bassPattern() const { return m_pat[1]; }
    int chord() const { return m_chord; }
    int chordSet() const { return m_chordSet; }
    QString chordSetName() const;
    QString chordNames() const;

    Q_INVOKABLE void start();
    Q_INVOKABLE void stop();
    Q_INVOKABLE void toggleTrack(int t);    // 0=drums 1=bass 2=lead
    Q_INVOKABLE void cyclePattern(int t);   // 0=drums 1=bass
    Q_INVOKABLE void changeBpm(int delta);
    Q_INVOKABLE void panic();
    Q_INVOKABLE void setChord(int i);       // 0..2 (keys 4/5/6)
    Q_INVOKABLE void cycleChordSet(int dir);// D-pad left/right (-1/+1)

    // called by the audio stream (GUI thread)
    void render(short *out, int frames);

    // called from the libaudioresource C callback (GUI thread)
    void handleResource(bool acquired);

signals:
    void playingChanged();
    void bpmChanged();
    void stepChanged();
    void tracksChanged();
    void patternsChanged();
    void chordChanged();

private:
    void recomputeTiming();
    void doStep();
    void gateOffAll();
    void writeVoice(int v, int ctrl, int freqN, int ad, int sr, int pw = 0x800);
    void silence(int v);
    void produce(short *out, int n);
    void audioLoop();            // worker thread: generate PCM, write to PulseAudio
    void openAudio();            // open PulseAudio + start the worker thread
    void closeAudio();           // stop the worker thread + close PulseAudio

    reSID::SID m_sid;
    pa_simple *m_pa = nullptr;   // PulseAudio playback stream
    std::thread m_thread;
    std::atomic<bool> m_running{false};
    QMutex m_lock;               // guards m_sid + sequencer state (GUI vs audio thread)
    void *m_ar = nullptr;        // audioresource_t* (acquire playback under Sailjail policy)
    bool m_wantPlay = false;     // user intends to play (audio starts once resource granted)

    double m_clock = 985248.0;   // PAL
    int m_rate = 44100;
    int m_bpm = 125;
    int m_step = -1;
    int m_samplesPerStep = 0;
    int m_samplesLeft = 0;
    int m_tail = 0;              // release tail (samples) for retriggering
    bool m_gatedOff = false;
    bool m_playing = false;
    bool m_active[3] = { true, true, true };
    int m_pat[2] = { 0, 0 };     // [0]=drum pattern, [1]=bass pattern
    int m_chord = 0;             // active chord in the set (0..2)
    int m_chordSet = 0;          // which chord set
    int m_arpPos = 0;            // lead arpeggio position
};

#endif // SIDENGINE_H
