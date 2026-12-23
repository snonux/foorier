package org.snonux.audio_capture

import android.annotation.SuppressLint
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioPlaybackCaptureConfiguration
import android.media.AudioRecord
import android.media.MediaRecorder
import android.media.projection.MediaProjection
import android.os.Build
import android.os.Process
import androidx.annotation.RequiresApi
import kotlin.concurrent.thread

private const val SAMPLE_RATE = 48000

/** About 10 ms a read: short enough that the picture follows the sound. */
private const val FRAMES_PER_READ = 512

/**
 * Reads PCM on its own thread and hands it over as interleaved stereo floats.
 * [onAudio] and [onFailure] are called on that thread.
 */
class PcmRecorder private constructor(
    private val record: AudioRecord,
    private val onAudio: (FloatArray) -> Unit,
    private val onFailure: () -> Unit,
) {
    @Volatile
    private var running = true
    private val reader = thread(name = "foorier-capture", start = false) { read() }

    private fun start() {
        record.startRecording()
        reader.start()
    }

    fun stop() {
        running = false
        // Unblocks a read that is waiting for sound.
        runCatching { record.stop() }
        reader.join(500)
        record.release()
    }

    private fun read() {
        Process.setThreadPriority(Process.THREAD_PRIORITY_AUDIO)
        val channels = record.channelCount
        val buffer = FloatArray(FRAMES_PER_READ * channels)
        while (running) {
            val count = record.read(buffer, 0, buffer.size, AudioRecord.READ_BLOCKING)
            if (count < 0) {
                if (running) onFailure()
                return
            }
            if (count > 0) onAudio(if (channels == 2) buffer.copyOf(count) else monoToStereo(buffer, count))
        }
    }

    private fun monoToStereo(mono: FloatArray, count: Int) = FloatArray(count * 2) { mono[it / 2] }

    companion object {
        private fun format(channelMask: Int) =
            AudioFormat.Builder()
                .setEncoding(AudioFormat.ENCODING_PCM_FLOAT)
                .setSampleRate(SAMPLE_RATE)
                .setChannelMask(channelMask)
                .build()

        private fun bufferBytes(channelMask: Int): Int {
            val least = AudioRecord.getMinBufferSize(SAMPLE_RATE, channelMask, AudioFormat.ENCODING_PCM_FLOAT)
            return maxOf(least, FRAMES_PER_READ * 2 * Float.SIZE_BYTES * 4)
        }

        // The plugin asks for RECORD_AUDIO before calling either function.
        @SuppressLint("MissingPermission")
        @RequiresApi(Build.VERSION_CODES.Q)
        fun playback(projection: MediaProjection, onAudio: (FloatArray) -> Unit, onFailure: () -> Unit): PcmRecorder {
            val config =
                AudioPlaybackCaptureConfiguration.Builder(projection)
                    .addMatchingUsage(AudioAttributes.USAGE_MEDIA)
                    .addMatchingUsage(AudioAttributes.USAGE_GAME)
                    .addMatchingUsage(AudioAttributes.USAGE_UNKNOWN)
                    .build()
            val record =
                AudioRecord.Builder()
                    .setAudioFormat(format(AudioFormat.CHANNEL_IN_STEREO))
                    .setBufferSizeInBytes(bufferBytes(AudioFormat.CHANNEL_IN_STEREO))
                    .setAudioPlaybackCaptureConfig(config)
                    .build()
            return PcmRecorder(record, onAudio, onFailure).also { it.start() }
        }

        @SuppressLint("MissingPermission")
        fun microphone(onAudio: (FloatArray) -> Unit, onFailure: () -> Unit): PcmRecorder {
            val record =
                AudioRecord.Builder()
                    // Voice recognition is the one source every phone must leave
                    // without automatic gain or noise suppression, which would
                    // eat the music.
                    .setAudioSource(MediaRecorder.AudioSource.VOICE_RECOGNITION)
                    .setAudioFormat(format(AudioFormat.CHANNEL_IN_MONO))
                    .setBufferSizeInBytes(bufferBytes(AudioFormat.CHANNEL_IN_MONO))
                    .build()
            return PcmRecorder(record, onAudio, onFailure).also { it.start() }
        }
    }
}
