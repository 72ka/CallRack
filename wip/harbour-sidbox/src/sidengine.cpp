#include "sidengine.h"

#include <QtMath>
#include <QDebug>
#include <cstring>

#include <pulse/simple.h>
#include <pulse/error.h>
#include <audioresource/audioresource.h>

using namespace reSID;

// libaudioresource C callback -> forward to the engine (runs on the GUI thread
// via the glib default context, which Qt's event loop pumps).
static void sidbox_ar_cb(audioresource_t *, bool acquired, void *user)
{
    static_cast<SidEngine *>(user)->handleResource(acquired);
}

// ---- preset patterns (16 steps) ----
// Melodies are either public-domain classics (the kind C64 games/demos actually
// used) or original grooves. No copyrighted SID compositions are reproduced.
//
// drums: 0=none 1=kick 2=snare 3=hat
static const int DRUMS[][16] = {
    { 1,0,3,0, 2,0,3,0, 1,0,3,0, 2,0,3,0 },   // four-on-floor
    { 1,0,0,3, 2,0,1,0, 0,3,1,0, 2,0,3,3 },   // breakbeat
    { 1,3,2,3, 1,3,2,3, 1,3,2,3, 1,3,2,1 },   // busy
    { 1,0,3,0, 2,0,3,1, 0,0,3,0, 2,0,1,3 },   // electro
    { 1,3,1,3, 2,3,1,3, 1,3,1,3, 2,3,1,1 },   // techno
    { 1,0,0,2, 0,0,1,0, 0,1,0,2, 0,0,1,0 },   // hip-hop
    { 1,0,0,0, 0,0,2,0, 0,0,1,0, 2,0,0,3 },   // half-time
};
// bass / lead: MIDI note, 0 = rest
static const int BASS[][16] = {
    { 36,0,0,0, 36,0,0,36, 43,0,0,0, 41,0,0,0 },
    { 36,0,36,0, 0,36,0,43, 34,0,34,0, 0,41,0,0 },
    { 29,29,0,29, 36,0,29,0, 31,31,0,31, 38,0,31,0 },
    { 36,0,48,0, 36,0,48,0, 41,0,53,0, 43,0,55,0 },   // octave pop
    { 36,0,38,0, 40,0,41,0, 43,0,41,0, 40,0,38,0 },   // walking
    { 0,36,0,36, 0,36,0,36, 0,34,0,34, 0,41,0,41 },   // offbeat
    { 48,0,55,0, 52,0,55,0, 48,0,55,0, 52,0,55,0 },   // Alberti (for the classics)
};
static const int LEAD[][16] = {
    { 72,0,76,0, 79,0,76,0, 72,0,74,0, 76,0,0,0 },         // arp (original)
    { 76,76,77,79, 79,77,76,74, 72,72,74,76, 76,74,74,0 }, // Ode to Joy — Beethoven (PD)
    { 84,0,83,0, 81,0,79,0, 77,0,79,0, 81,0,83,0 },        // arp 2 (original)
    { 74,67,69,71, 72,74,67,67, 76,72,74,76, 78,79,67,0 }, // Minuet in G — Petzold/Bach (PD)
    { 79,74,79,74, 79,83,74,0, 67,71,74,79, 79,0,0,0 },    // Eine kleine Nachtmusik — Mozart (PD)
    { 76,75,76,75, 76,71,74,72, 69,0,72,76, 71,0,0,0 },    // Für Elise — Beethoven (PD)
    { 69,69,76,76, 81,0,79,76, 74,72,71,69, 71,0,69,0 },   // Scarborough Fair — trad. (PD)
    { 69,72,76,72, 69,72,76,72, 68,71,75,71, 67,71,74,71 },// minor chip arp (original)
};
static const int N_DRUMS = int(sizeof(DRUMS) / sizeof(DRUMS[0]));
static const int N_BASS  = int(sizeof(BASS)  / sizeof(BASS[0]));
static const int N_LEAD  = int(sizeof(LEAD)  / sizeof(LEAD[0]));

static int noteToFreqN(int midi, double clock) {
    double hz = 440.0 * qPow(2.0, (midi - 69) / 12.0);
    return int(hz * 16777216.0 / clock + 0.5) & 0xffff;
}

SidEngine::SidEngine(QObject *parent) : QObject(parent)
{
    // MOS6581: the 8580 DAC/waveform tables come out empty in this vendored
    // reSID build (plain-C++ fallback), so 8580 produced pure silence. 6581 is
    // the classic SID sound and works.
    m_sid.set_chip_model(MOS6581);
    m_sid.set_sampling_parameters(m_clock, SAMPLE_FAST, double(m_rate));
    m_sid.reset();
    m_sid.write(24, 0x0f);           // volume max, no filter
    recomputeTiming();

    // Acquire the "media" audio resource while playing, or PulseAudio corks our
    // stream under the Sailjail policy (silent from the launcher, fine from a
    // terminal). Same reason DuoFM depends on libaudioresource.
    m_ar = audioresource_init(AUDIO_RESOURCE_MEDIA, sidbox_ar_cb, this);
}

SidEngine::~SidEngine()
{
    stop();
    if (m_ar) { audioresource_free(static_cast<audioresource_t *>(m_ar)); m_ar = nullptr; }
}

void SidEngine::recomputeTiming()
{
    // 16 steps per bar, 4 steps per beat -> step = a 16th note
    double stepSec = 60.0 / double(m_bpm) / 4.0;
    m_samplesPerStep = int(stepSec * m_rate);
    if (m_samplesPerStep < 1) m_samplesPerStep = 1;
    m_tail = qMin(m_samplesPerStep / 4, m_rate / 40); // short gap to retrigger
}

void SidEngine::openAudio()
{
    if (m_running.load()) return;

    {
        QMutexLocker lk(&m_lock);
        m_sid.reset();
        m_sid.write(24, 0x0f);
        m_step = -1;
        m_samplesLeft = 0;
        m_gatedOff = false;
    }

    // Play raw PCM straight to PulseAudio (QtMultimedia's QAudioOutput is
    // unreliable on this device). libpulse-simple is always present.
    pa_sample_spec ss;
    ss.format = PA_SAMPLE_S16LE;
    ss.rate = quint32(m_rate);
    ss.channels = 1;
    int err = 0;
    m_pa = pa_simple_new(nullptr, "SIDbox", PA_STREAM_PLAYBACK, nullptr,
                         "music", &ss, nullptr, nullptr, &err);
    if (!m_pa) {
        qWarning() << "SIDbox: pa_simple_new failed:" << pa_strerror(err);
        return;
    }

    m_running = true;
    m_thread = std::thread([this]() { audioLoop(); });
}

void SidEngine::closeAudio()
{
    m_running = false;
    if (m_thread.joinable())
        m_thread.join();
    if (m_pa) {
        pa_simple_free(m_pa);
        m_pa = nullptr;
    }
    {
        QMutexLocker lk(&m_lock);
        for (int v = 0; v < 3; ++v) silence(v);
    }
}

void SidEngine::handleResource(bool acquired)
{
    if (acquired) {
        if (m_wantPlay) openAudio();
    } else {
        closeAudio();     // resource lost (e.g. an incoming call): pause audio
    }
}

void SidEngine::start()
{
    if (m_wantPlay) return;
    m_wantPlay = true;
    if (m_ar)
        audioresource_acquire(static_cast<audioresource_t *>(m_ar));  // un-corks the stream under the policy
    openAudio();                                                      // start playing right away
    if (!m_playing) { m_playing = true; emit playingChanged(); }
}

void SidEngine::audioLoop()
{
    const int CHUNK = 1024;            // frames (~23 ms at 44.1 kHz)
    short buf[1024];
    while (m_running.load()) {
        {
            QMutexLocker lk(&m_lock);
            render(buf, CHUNK);
        }
        int err = 0;
        if (pa_simple_write(m_pa, buf, size_t(CHUNK) * sizeof(short), &err) < 0) {
            qWarning() << "SIDbox: pa_simple_write failed:" << pa_strerror(err);
            break;
        }
    }
}

void SidEngine::stop()
{
    m_wantPlay = false;
    closeAudio();
    if (m_ar)
        audioresource_release(static_cast<audioresource_t *>(m_ar));
    if (m_playing) { m_playing = false; emit playingChanged(); }
}

void SidEngine::toggleTrack(int t)
{
    if (t < 0 || t > 2) return;
    {
        QMutexLocker lk(&m_lock);
        m_active[t] = !m_active[t];
        if (!m_active[t]) silence(t);
    }
    emit tracksChanged();
}

void SidEngine::cyclePattern(int t)
{
    if (t < 0 || t > 2) return;
    {
        QMutexLocker lk(&m_lock);
        int n = (t == 0) ? N_DRUMS : (t == 1 ? N_BASS : N_LEAD);
        m_pat[t] = (m_pat[t] + 1) % n;
    }
    emit patternsChanged();
}

void SidEngine::changeBpm(int delta)
{
    {
        QMutexLocker lk(&m_lock);
        m_bpm = qBound(60, m_bpm + delta, 220);
        recomputeTiming();
    }
    emit bpmChanged();
}

void SidEngine::panic()
{
    QMutexLocker lk(&m_lock);
    for (int v = 0; v < 3; ++v) silence(v);
}

void SidEngine::silence(int v)
{
    int b = v * 7;
    m_sid.write(b + 4, 0x00);   // gate off, no waveform
    m_sid.write(b + 5, 0x00);
    m_sid.write(b + 6, 0x00);
}

void SidEngine::writeVoice(int v, int ctrl, int freqN, int ad, int sr, int pw)
{
    int b = v * 7;
    m_sid.write(b + 0, freqN & 0xff);
    m_sid.write(b + 1, (freqN >> 8) & 0xff);
    m_sid.write(b + 2, pw & 0xff);
    m_sid.write(b + 3, (pw >> 8) & 0x0f);
    m_sid.write(b + 5, ad);
    m_sid.write(b + 6, sr);
    m_sid.write(b + 4, ctrl);   // write control last (gate edge)
}

void SidEngine::gateOffAll()
{
    for (int v = 0; v < 3; ++v) {
        int b = v * 7;
        // clear only the gate bit so the envelope releases (keeps waveform)
        // (simplest: write 0 control; a fresh note next step re-gates)
        m_sid.write(b + 4, 0x00);
    }
    m_gatedOff = true;
}

void SidEngine::doStep()
{
    m_step = (m_step + 1) % 16;
    m_gatedOff = false;

    // drums on voice 1
    if (m_active[0]) {
        int d = DRUMS[m_pat[0]][m_step];
        if (d == 1)       writeVoice(0, 0x11, noteToFreqN(28, m_clock), 0x08, 0x00); // kick (tri)
        else if (d == 2)  writeVoice(0, 0x81, noteToFreqN(58, m_clock), 0x08, 0x00); // snare (noise)
        else if (d == 3)  writeVoice(0, 0x81, noteToFreqN(84, m_clock), 0x00, 0x00); // hat (noise)
        else              silence(0);
    }
    // bass on voice 2 (sawtooth)
    if (m_active[1]) {
        int n = BASS[m_pat[1]][m_step];
        if (n > 0) writeVoice(1, 0x21, noteToFreqN(n, m_clock), 0x09, 0xa8);
        else       m_sid.write(1 * 7 + 4, 0x00);
    }
    // lead on voice 3 (pulse)
    if (m_active[2]) {
        int n = LEAD[m_pat[2]][m_step];
        if (n > 0) writeVoice(2, 0x41, noteToFreqN(n, m_clock), 0x18, 0xc9);
        else       m_sid.write(2 * 7 + 4, 0x00);
    }
    emit stepChanged();
}

void SidEngine::produce(short *out, int n)
{
    int done = 0;
    while (done < n) {
        cycle_count delta = cycle_count((n - done) * m_clock / m_rate) + 1;
        done += m_sid.clock(delta, out + done, n - done);
    }
}

void SidEngine::render(short *out, int frames)
{
    int pos = 0;
    while (pos < frames) {
        if (m_samplesLeft <= 0) { doStep(); m_samplesLeft = m_samplesPerStep; }
        // release tail: gate off shortly before the next step to retrigger
        if (!m_gatedOff && m_samplesLeft <= m_tail) gateOffAll();
        int run = qMin(frames - pos, m_samplesLeft);
        produce(out + pos, run);
        pos += run;
        m_samplesLeft -= run;
    }
}
