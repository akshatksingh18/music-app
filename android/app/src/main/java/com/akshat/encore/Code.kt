package com.akshat.encore

/** A QR code (version 5, low correction, mask 0) for a link of up to 106 characters. */
object Code {
    private const val SIDE = 37
    private const val DATA = 108
    private const val CHECK = 26

    fun of(text: String): Array<BooleanArray> {
        val bytes = text.toByteArray().take(DATA - 2)
        val bits = ArrayList<Boolean>()
        fun put(value: Int, count: Int) { for (at in count - 1 downTo 0) bits += value shr at and 1 == 1 }
        put(4, 4); put(bytes.size, 8); for (one in bytes) put(one.toInt() and 255, 8); put(0, 4)
        while (bits.size % 8 != 0) bits += false
        var pad = 0
        while (bits.size < DATA * 8) put(if (pad++ % 2 == 0) 0xEC else 0x11, 8)
        for (one in check(IntArray(DATA) { at -> (0 until 8).fold(0) { sum, bit -> sum * 2 + if (bits[at * 8 + bit]) 1 else 0 } })) put(one, 8)

        val dark = Array(SIDE) { BooleanArray(SIDE) }; val fixed = Array(SIDE) { BooleanArray(SIDE) }
        fun set(x: Int, y: Int, on: Boolean) { if (x in 0 until SIDE && y in 0 until SIDE) { dark[y][x] = on; fixed[y][x] = true } }
        for (at in 0 until SIDE) { set(at, 6, at % 2 == 0); set(6, at, at % 2 == 0) }
        for ((left, top) in listOf(0 to 0, SIDE - 7 to 0, 0 to SIDE - 7)) for (y in -1..7) for (x in -1..7) {
            val ring = maxOf(kotlin.math.abs(x - 3), kotlin.math.abs(y - 3))
            set(left + x, top + y, ring <= 3 && ring != 2)
        }
        for (y in -2..2) for (x in -2..2) set(30 + x, 30 + y, maxOf(kotlin.math.abs(x), kotlin.math.abs(y)) != 1)
        val format = 0b111011111000100
        for (at in 0 until 15) {
            val on = format shr at and 1 == 1
            if (at < 8) set(SIDE - 1 - at, 8, on) else set(8, SIDE - 15 + at, on)
            when { at < 6 -> set(8, at, on); at < 8 -> set(8, at + 1, on); at == 8 -> set(7, 8, on); else -> set(14 - at, 8, on) }
        }
        set(8, SIDE - 8, true)

        var next = 0; var up = true; var right = SIDE - 1
        while (right > 0) {
            if (right == 6) right--
            for (step in 0 until SIDE) {
                val y = if (up) SIDE - 1 - step else step
                for (x in listOf(right, right - 1)) if (!fixed[y][x]) dark[y][x] = (next < bits.size && bits[next++]) != ((x + y) % 2 == 0)
            }
            up = !up; right -= 2
        }
        return dark
    }

    private fun check(data: IntArray): IntArray {
        val power = IntArray(512); val log = IntArray(256)
        var value = 1
        for (at in 0 until 255) { power[at] = value; power[at + 255] = value; log[value] = at; value = value shl 1; if (value > 255) value = value xor 0x11D }
        fun times(one: Int, other: Int) = if (one == 0 || other == 0) 0 else power[log[one] + log[other]]
        var maker = intArrayOf(1)
        for (at in 0 until CHECK) maker = IntArray(maker.size + 1) { place -> (maker.getOrElse(place) { 0 }) xor (if (place > 0) times(maker[place - 1], power[at]) else 0) }
        val left = IntArray(CHECK)
        for (one in data) {
            val lead = one xor left[0]
            for (at in 0 until CHECK) left[at] = (if (at + 1 < CHECK) left[at + 1] else 0) xor times(maker[at + 1], lead)
        }
        return left
    }
}
