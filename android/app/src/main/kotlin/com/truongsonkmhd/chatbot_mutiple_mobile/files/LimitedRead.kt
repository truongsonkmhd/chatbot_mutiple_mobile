package com.truongsonkmhd.chatbot_mutiple_mobile.files

import java.io.ByteArrayOutputStream
import java.io.InputStream

/** Đọc tối đa [limit] byte rồi dừng, dù nguồn khai cỡ nhỏ hơn thật. */
internal fun readUpTo(input: InputStream, limit: Int): ByteArray {
    val output = ByteArrayOutputStream()
    val buffer = ByteArray(64 * 1024)
    while (output.size() < limit) {
        val count = input.read(buffer, 0, minOf(buffer.size, limit - output.size()))
        if (count < 0) break
        output.write(buffer, 0, count)
    }
    return output.toByteArray()
}
