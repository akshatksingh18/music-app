package com.akshat.encore

import android.icu.text.Transliterator
import android.os.Build

/**
 * Lyrics in Latin letters: Hindi, Punjabi, Gujarati, Telugu and Kannada as people type them ("pyaar"), a
 * port of `IndicRomanizer.swift`; other scripts with Android's own transliteration.
 */
object Pronounce {
    fun applies(text: String) = text.any { it.isLetter() && it.code > 0x024F && it.code !in 0x1E00..0x1EFF }

    fun line(text: String): String? {
        if (!applies(text)) return null
        var spoken = romanize(text)
        if (applies(spoken) && Build.VERSION.SDK_INT >= 29) spoken = runCatching { Transliterator.getInstance("Any-Latin; Latin-ASCII").transliterate(spoken) }.getOrDefault(spoken)
        return spoken.trim().takeIf { it.isNotEmpty() && it != text }
    }

    fun romanize(text: String): String {
        val out = StringBuilder(); val word = mutableListOf<Int>(); var southern = false
        fun flush() { out.append(spell(word, southern)); word.clear() }
        for (code in text.codePoints().toArray()) {
            val value = shared(code)
            southern = if (value == code) southern && word.isNotEmpty() else code >= 0x0C00
            val digit = when (value) { in 0x0966..0x096F -> value - 0x0966; in 0x0A66..0x0A6F -> value - 0x0A66; else -> null }
            when {
                digit != null -> { flush(); out.append(digit) }
                indic(value) && value !in dropped -> word += value
                else -> { flush(); if (value !in dropped) out.appendCodePoint(code) }
            }
        }
        flush()
        return out.toString()
    }

    private class Syllable(val consonant: String, var vowel: String?, val doubled: Boolean = false) {
        var nasal = false; var visarga = false; var silent = false
        val sounded get() = vowel != null && !silent
    }

    private fun spell(word: List<Int>, southern: Boolean): String {
        if (word.isEmpty()) return ""
        val syllables = parse(word)
        if (!southern) dropSilentA(syllables)
        val text = StringBuilder()
        syllables.forEachIndexed { at, one ->
            val next = syllables.getOrNull(at + 1); val previous = syllables.getOrNull(at - 1)
            var consonant = one.consonant
            if (previous != null && previous.vowel == null && !southern) {
                if (consonant == "v") consonant = "w"
                if (consonant == "n" && previous.consonant == "j") { text.setLength(text.length - 1); text.append("g"); consonant = "y" }
            }
            if (one.doubled && consonant.isNotEmpty()) text.append(consonant.first())
            text.append(consonant)
            if (one.sounded) {
                val inside = one.nasal || next != null
                text.append(when (one.vowel) { "aa" -> if (inside) "aa" else "a"; "ii" -> if (inside) "ee" else "i"; "uu" -> if (inside) "oo" else "u"; "e" -> if (one.nasal && !southern) "ei" else "e"; else -> one.vowel })
            }
            if (one.nasal) { val following = next?.consonant?.firstOrNull(); text.append(if (next == null && southern || following in listOf('p', 'b', 'm')) "m" else "n") }
            if (one.visarga) text.append("h")
        }
        return text.toString()
    }

    private fun parse(word: List<Int>): List<Syllable> {
        val found = mutableListOf<Syllable>(); var double = false; var at = 0
        while (at < word.size) {
            val value = word[at]
            val consonant = consonants[value]; val vowel = vowels[value]; val sign = signs[value]
            when {
                consonant != null -> {
                    val dotted = word.getOrNull(at + 1) in listOf(0x093C, 0x0A3C)
                    found += Syllable(if (dotted) withNukta[value] ?: consonant else consonant, "a", double)
                    if (dotted) at++
                    double = false
                }
                vowel != null -> found += Syllable("", vowel)
                found.isNotEmpty() && sign != null -> found.last().vowel = sign
                found.isNotEmpty() && (value == 0x094D || value == 0x0A4D) -> found.last().vowel = null
                found.isNotEmpty() && value in listOf(0x0901, 0x0902, 0x0A02, 0x0A70) -> found.last().nasal = true
                found.isNotEmpty() && value == 0x0903 -> found.last().visarga = true
                value == 0x0A71 -> double = true
            }
            at++
        }
        return found
    }

    /** The silent "a" at a word's end and between two sounded syllables (kar-na, not ka-ra-na). */
    private fun dropSilentA(all: List<Syllable>) {
        if (all.size < 2) return
        val last = all.last()
        if (last.vowel == "a" && last.consonant.isNotEmpty() && !last.nasal && !last.visarga && all[all.size - 2].vowel != null) last.silent = true
        for (at in all.size - 2 downTo 1) {
            val one = all[at]; val previous = all[at - 1]
            if (one.vowel != "a" || one.consonant.isEmpty() || one.nasal || one.silent || !previous.sounded || previous.nasal || !all[at + 1].sounded) continue
            if (at >= 2 && all[at - 2].vowel == null && previous.consonant.isNotEmpty()) continue
            one.silent = true
        }
    }

    private fun indic(value: Int) = shared(value).let { it in 0x0900..0x097F || it in 0x0A00..0x0A7F }
    /** Gujarati, Telugu and Kannada are laid out as Devanagari, so each letter has its twin there. */
    private fun shared(value: Int) = if (value in 0x0A80..0x0AFF || value in 0x0C00..0x0CFF) 0x0900 + (value and 0x7F) else value
    private val dropped = setOf(0x093D, 0x0964, 0x0965)
    private val consonants = mapOf(
        0x0915 to "k", 0x0916 to "kh", 0x0917 to "g", 0x0918 to "gh", 0x0919 to "n", 0x091A to "ch", 0x091B to "chh", 0x091C to "j", 0x091D to "jh", 0x091E to "n",
        0x091F to "t", 0x0920 to "th", 0x0921 to "d", 0x0922 to "dh", 0x0923 to "n", 0x0924 to "t", 0x0925 to "th", 0x0926 to "d", 0x0927 to "dh", 0x0928 to "n",
        0x092A to "p", 0x092B to "ph", 0x092C to "b", 0x092D to "bh", 0x092E to "m", 0x092F to "y", 0x0930 to "r", 0x0931 to "r", 0x0932 to "l", 0x0933 to "l",
        0x0935 to "v", 0x0936 to "sh", 0x0937 to "sh", 0x0938 to "s", 0x0939 to "h", 0x0958 to "q", 0x0959 to "kh", 0x095A to "gh", 0x095B to "z", 0x095C to "d",
        0x095D to "dh", 0x095E to "f", 0x095F to "y", 0x0A15 to "k", 0x0A16 to "kh", 0x0A17 to "g", 0x0A18 to "gh", 0x0A19 to "n", 0x0A1A to "ch", 0x0A1B to "chh",
        0x0A1C to "j", 0x0A1D to "jh", 0x0A1E to "n", 0x0A1F to "t", 0x0A20 to "th", 0x0A21 to "d", 0x0A22 to "dh", 0x0A23 to "n", 0x0A24 to "t", 0x0A25 to "th",
        0x0A26 to "d", 0x0A27 to "dh", 0x0A28 to "n", 0x0A2A to "p", 0x0A2B to "ph", 0x0A2C to "b", 0x0A2D to "bh", 0x0A2E to "m", 0x0A2F to "y", 0x0A30 to "r",
        0x0A32 to "l", 0x0A33 to "l", 0x0A35 to "v", 0x0A36 to "sh", 0x0A38 to "s", 0x0A39 to "h", 0x0A59 to "kh", 0x0A5A to "gh", 0x0A5B to "z", 0x0A5C to "d",
        0x0A5E to "f",
    )
    private val withNukta = mapOf(
        0x0915 to "q", 0x0916 to "kh", 0x0917 to "gh", 0x091C to "z", 0x0921 to "d", 0x0922 to "dh", 0x092B to "f", 0x092F to "y", 0x0A16 to "kh", 0x0A17 to "gh",
        0x0A1C to "z", 0x0A2B to "f", 0x0A32 to "l", 0x0A38 to "sh",
    )
    private val vowels = mapOf(
        0x0905 to "a", 0x0906 to "aa", 0x0907 to "i", 0x0908 to "ii", 0x0909 to "u", 0x090A to "uu", 0x090B to "ri", 0x090D to "e", 0x090E to "e", 0x090F to "e",
        0x0910 to "ai", 0x0911 to "o", 0x0912 to "o", 0x0913 to "o", 0x0914 to "au", 0x0A05 to "a", 0x0A06 to "aa", 0x0A07 to "i", 0x0A08 to "ii", 0x0A09 to "u",
        0x0A0A to "uu", 0x0A0F to "e", 0x0A10 to "ai", 0x0A13 to "o", 0x0A14 to "au",
    )
    private val signs = mapOf(
        0x093E to "aa", 0x093F to "i", 0x0940 to "ii", 0x0941 to "u", 0x0942 to "uu", 0x0943 to "ri", 0x0945 to "e", 0x0946 to "e", 0x0947 to "e", 0x0948 to "ai",
        0x0949 to "o", 0x094A to "o", 0x094B to "o", 0x094C to "au", 0x0A3E to "aa", 0x0A3F to "i", 0x0A40 to "ii", 0x0A41 to "u", 0x0A42 to "uu", 0x0A47 to "e",
        0x0A48 to "ai", 0x0A4B to "o", 0x0A4C to "au",
    )
}
