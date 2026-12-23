package org.snonux.foorier.testplayer;

import android.app.Activity;
import android.media.AudioAttributes;
import android.media.AudioFormat;
import android.media.AudioTrack;
import android.os.Bundle;

/**
 * Only for tool/e2e_android.sh: another app that plays music, which Foorier
 * should hear. Loops a tone that beats twice a second and goes to the background.
 * The extra "hz" picks the tone; 0 is silence.
 */
public class Player extends Activity {
    private static AudioTrack track;

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        if (track != null) track.release();
        track = null;
        int hz = getIntent().getIntExtra("hz", 440);
        if (hz > 0) play(hz);
        finish();
    }

    private static void play(int hz) {
        int rate = 48000;
        short[] samples = new short[rate];
        for (int i = 0; i < samples.length; i++) {
            double fade = Math.exp(-1.0 * (i % (rate / 2)) / (rate / 2.0));
            samples[i] = (short) (20000 * fade * Math.sin(2 * Math.PI * hz * i / rate));
        }
        track = new AudioTrack.Builder()
            .setAudioAttributes(new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).build())
            .setAudioFormat(new AudioFormat.Builder().setSampleRate(rate)
                .setEncoding(AudioFormat.ENCODING_PCM_16BIT).setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build())
            .setTransferMode(AudioTrack.MODE_STATIC).setBufferSizeInBytes(samples.length * 2).build();
        track.write(samples, 0, samples.length);
        track.setLoopPoints(0, samples.length, -1);
        track.play();
    }
}
