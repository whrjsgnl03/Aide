package app.aide.mobile.protocol

object Chunker {
    const val MAX_FRAME = 256 * 1024
    const val MAX_FILE = 100 * 1024 * 1024
    /** base64 로 부풀어도(×4/3) 한 프레임 256KB 안에 들어가게 */
    const val CHUNK_SIZE = 180 * 1024

    fun chunks(data: ByteArray, size: Int = CHUNK_SIZE): List<ByteArray> =
        if (data.isEmpty()) listOf(ByteArray(0)) else (data.indices step size).map { data.copyOfRange(it, minOf(it + size, data.size)) }
}
