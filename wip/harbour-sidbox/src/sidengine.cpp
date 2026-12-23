#include "sidengine.h"

#include <QAudioOutput>
#include <QAudioFormat>
#include <QAudioDeviceInfo>
#include <QTimer>
#include <QtMath>
#include <QDebug>
#include <cstring>

using namespace reSID;

// ---- preset patterns (16 steps) ----
// drums: 0=none 1=kick 2=snare 3=hat
static const int DRUMS[][16] = {
    { 1,0,3,0, 2,0,3,0, 1,0,3,0, 2,0,3,0 },   // four-on-floor
    { 1,0,0,3, 2,0,1,0, 0,3,1,0, 2,0,3,3 },   // breakbeat-ish
    { 1,3,2,3, 1,3,2,3, 1,3,2,3, 1,3,2,1 },   // busy
};
// bass / lead: MIDI note, 0 = rest
static const int BASS[][16] = {
    { 36,0,0,0, 36,0,0,36, 43,0,0,0, 41,0,0,0 },
    { 36,0,36,0, 0,36,0,43, 34,0,34,0, 0,41,0,0 },
    { 29,29,0,29, 36,0,29,0, 31,31,0,31, 38,0,31,0 },
};
static const int LEAD[][16] = {
    { 72,0,76,0, 79,0,76,0, 72,0,74,0, 76,0,0,0 },      // arp
    { 76,76,77,79, 79,77,76,74, 72,72,74,76, 76,74,74,0 }, // Ode to Joy (public domain)
    { 84,0,83,0, 81,0,79,0, 77,0,79,0, 81,0,83,0 },
};
static const int N_DRUMS = 3, N_BASS = 3, N_LEAD = 3;

static int noteToFreqN(int midi, double clock) {
    double hz = 440.0 * qPow(2.0, (midi - 69) / 12.0);
    return int(hz * 16777216.0 / clock + 0.5) & 0xffff;
}

SidEngine::SidEngine(QObject *parent) : QObject(parent)
{
    m_sid.set_chip_model(MOS8580);
    m_sid.set_sampling_parameters(m_clock, SAMPLE_FAST, double(m_rate));
    m_sid.reset();
    m_sid.write(24, 0x0f);           // volume max, no filter
    recomputeTiming();
}

SidEngine::~SidEngine() { stop(); }

void SidEngine::recomputeTiming()
{
    // 16 steps per bar, 4 steps per beat -> step = a 16th note
    double stepSec = 60.0 / double(m_bpm) / 4.0;
    m_samplesPerStep = int(stepSec * m_rate);
    if (m_samplesPerStep < 1) m_samplesPerStep = 1;
    m_tail = qMin(m_samplesPerStep / 4, m_rate / 40); // short gap to retrigger
}

void SidEngine::start()
{
    if (m_playing) return;

    QAudioFormat fmt;
    fmt.setSampleRate(m_rate);
    fmt.setChannelCount(1);
    fmt.setSampleSize(16);
    fmt.setCodec("audio/pcm");
    fmt.setByteOrder(QAudioFormat::LittleEndian);
    fmt.setSampleType(QAudioFormat::SignedInt);

    const QAudioDeviceInfo dev = QAudioDeviceInfo::defaultOutputDevice();
    qWarning() << "SIDbox: outputs=" << QAudioDeviceInfo::availableDevices(QAudio::AudioOutput).size()
               << "default=" << dev.deviceName()
               << "formatSupported=" << dev.isFormatSupported(fmt);
    if (dev.isNull())
        qWarning() << "SIDbox: NO audio output backend (QtMultimedia audio plugin missing?)";
    if (!dev.isFormatSupported(fmt)) {
        const QAudioFormat near = dev.nearestFormat(fmt);
        qWarning() << "SIDbox: nearestFormat rate=" << near.sampleRate()
                   << "ch=" << near.channelCount() << "bits=" << near.sampleSize()
                   << "type=" << near.sampleType();
    }

    // (re)create the output each start so a changed default device is picked up
    if (m_audio) { m_audio->stop(); m_audio->deleteLater(); m_audio = nullptr; }
    m_audio = new QAudioOutput(fmt, this);
    connect(m_audio, &QAudioOutput::stateChanged, this, [this](QAudio::State s) {
        qWarning() << "SIDbox: audio state=" << s << "error=" << m_audio->error();
    });

    m_sid.reset();
    m_sid.write(24, 0x0f);
    m_step = -1;
    m_samplesLeft = 0;
    m_gatedOff = false;

    // Push mode: QAudioOutput gives us a device to write to, and a timer tops it
    // up while there is room. (Pull mode / QIODevice::readData is unreliable on
    // the Sailfish gstreamer backend.)
    m_out = m_audio->start();
    qWarning() << "SIDbox: started, bufferSize=" << m_audio->bufferSize()
               << "periodSize=" << m_audio->periodSize()
               << "state=" << m_audio->state() << "error=" << m_audio->error();
    if (!m_pump) {
        m_pump = new QTimer(this);
        m_pump->setInterval(15);
        connect(m_pump, &QTimer::timeout, this, &SidEngine::pump);
    }
    m_pump->start();
    pump();   // prime the buffer immediately

    m_playing = true;
    emit playingChanged();
}

void SidEngine::pump()
{
    if (!m_audio || !m_out)
        return;
    int freeBytes = m_audio->bytesFree();
    if (freeBytes < 2)
        return;
    freeBytes &= ~1;                       // whole 16-bit frames
    QByteArray buf(freeBytes, Qt::Uninitialized);
    render(reinterpret_cast<short *>(buf.data()), freeBytes / 2);
    m_out->write(buf.constData(), buf.size());
}

void SidEngine::stop()
{
    if (m_pump) m_pump->stop();
    if (m_audio) m_audio->stop();
    m_out = nullptr;
    for (int v = 0; v < 3; ++v) silence(v);
    if (m_playing) { m_playing = false; emit playingChanged(); }
}

void SidEngine::toggleTrack(int t)
{
    if (t < 0 || t > 2) return;
    m_active[t] = !m_active[t];
    if (!m_active[t]) silence(t);
    emit tracksChanged();
}

void SidEngine::cyclePattern(int t)
{
    if (t < 0 || t > 2) return;
    int n = (t == 0) ? N_DRUMS : (t == 1 ? N_BASS : N_LEAD);
    m_pat[t] = (m_pat[t] + 1) % n;
    emit patternsChanged();
}

void SidEngine::changeBpm(int delta)
{
    m_bpm = qBound(60, m_bpm + delta, 220);
    recomputeTiming();
    emit bpmChanged();
}

void SidEngine::panic()
{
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
