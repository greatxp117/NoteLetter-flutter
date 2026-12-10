package xp.NoteLetter.Flutter.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import com.google.android.gms.tasks.Tasks
import com.google.firebase.auth.FirebaseAuth
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale
import java.util.TimeZone
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import xp.NoteLetter.Flutter.R

/**
 * The home-screen widget on Android (5.100.0, ADR-293; screens/widget.md).
 *
 * **Written to the spec and never built or run** — Xavier chose it blind on
 * 2026-12-04 (ADR-293 §Android). The iOS widget (ios/Widget) is the one that
 * has been seen; this mirrors its reader (LetterRead.swift) and its links.
 *
 * It runs in the app's own process, so it reads the letter with the app's own
 * Firebase session: the ID token, then two Firestore REST reads (the settings
 * document and the newest ten letters, projected — never `html_body`). The
 * last read is kept, so a failed read keeps the last letter drawn (§States).
 */
class LetterWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val pending = goAsync()
        refresh(context.applicationContext, manager, ids) { pending.finish() }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context, manager: AppWidgetManager, id: Int, options: Bundle,
    ) {
        val pending = goAsync()
        refresh(context.applicationContext, manager, intArrayOf(id)) { pending.finish() }
    }

    companion object {
        private val io = Executors.newSingleThreadExecutor()
        private const val PREFS = "nl.widget"
        private const val CACHE = "snapshot"
        private const val EMULATOR = "emulator"

        /** The app asks for a redraw (`xp.noteletter/widget`, lib/services/home_widget.dart). */
        fun requestUpdate(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, LetterWidget::class.java))
            if (ids.isNotEmpty()) refresh(context.applicationContext, manager, ids) {}
        }

        /** A DEBUG app's emulator address, or null on prod (`xp.noteletter/share_config`). */
        fun setEmulator(context: Context, config: Map<*, *>?) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().apply {
                if (config == null) remove(EMULATOR) else putString(EMULATOR, JSONObject(config).toString())
            }.apply()
        }

        private fun refresh(context: Context, manager: AppWidgetManager, ids: IntArray, done: () -> Unit) {
            io.execute {
                try {
                    val state = read(context)
                    for (id in ids) manager.updateAppWidget(id, views(context, state, manager.getAppWidgetOptions(id)))
                } catch (e: Exception) {
                    android.util.Log.e("NoteLetter", "widget: the redraw failed", e)
                } finally {
                    done()
                }
            }
        }

        // ── The read ─────────────────────────────────────────────────────────

        private sealed class State {
            data class Letter(val letter: JSONObject, val readAloud: Boolean) : State()
            object None : State()
            object SignedOut : State()
            object Refused : State()
            object Unread : State()
        }

        private fun debuggable(context: Context) =
            (context.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0

        private fun read(context: Context): State {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val emulator = if (debuggable(context)) prefs.getString(EMULATOR, null)?.let { JSONObject(it) } else null
            // A debug build with no emulator address refuses, as a debug app does
            // (umbrella law 1).
            if (debuggable(context) && emulator == null) return State.Refused
            val auth = FirebaseAuth.getInstance()
            if (emulator != null) {
                try {
                    auth.useEmulator(emulator.optString("host", "10.0.2.2"), emulator.optInt("authPort", 9599))
                } catch (_: IllegalStateException) {
                    // The app in this process already pointed Auth at it.
                }
            }
            val user = auth.currentUser ?: run {
                prefs.edit().remove(CACHE).apply()
                return State.SignedOut
            }
            val base = if (emulator != null) {
                "http://${emulator.optString("host", "10.0.2.2")}:${emulator.optInt("firestorePort", 8580)}"
            } else {
                "https://firestore.googleapis.com"
            } + "/v1/projects/noteletter-7a111/databases/(default)/documents"
            return try {
                val token = Tasks.await(user.getIdToken(false), 20, TimeUnit.SECONDS).token
                    ?: throw IllegalStateException("no token")
                val settings = get("$base/users/${user.uid}/settings/newsletter", token)
                val rows = JSONArray(post("$base:runQuery", query(user.uid), token))
                val fields = settings?.let { JSONObject(it).optJSONObject("fields") } ?: JSONObject()
                val readAloud = fields.optJSONObject("readAloud")?.optBoolean("booleanValue") == true
                val letter = featured(rows)
                val snap = JSONObject().put("uid", user.uid).put("readAloud", readAloud).put("letter", letter)
                prefs.edit().putString(CACHE, snap.toString()).apply()
                if (letter == null) State.None else State.Letter(letter, readAloud)
            } catch (e: Exception) {
                android.util.Log.e("NoteLetter", "widget: the letter read failed", e)
                val cached = prefs.getString(CACHE, null)?.let { JSONObject(it) }
                    ?.takeIf { it.optString("uid") == user.uid }
                val letter = cached?.optJSONObject("letter")
                when {
                    letter != null -> State.Letter(letter, cached.optBoolean("readAloud"))
                    cached != null -> State.None
                    else -> State.Unread
                }
            }
        }

        private val projection = listOf(
            "subject", "generated_at", "status", "kind", "chunk_ids",
            "letter_no", "lede", "contents", "narration_text", "reading_minutes",
        )

        private fun query(uid: String): String = JSONObject().put(
            "structuredQuery", JSONObject()
                .put("from", JSONArray().put(JSONObject().put("collectionId", "newsletters")))
                .put("where", JSONObject().put("fieldFilter", JSONObject()
                    .put("field", JSONObject().put("fieldPath", "user_id"))
                    .put("op", "EQUAL")
                    .put("value", JSONObject().put("stringValue", uid))))
                .put("orderBy", JSONArray().put(JSONObject()
                    .put("field", JSONObject().put("fieldPath", "generated_at"))
                    .put("direction", "DESCENDING")))
                .put("select", JSONObject().put("fields",
                    JSONArray().apply { projection.forEach { put(JSONObject().put("fieldPath", it)) } }))
                .put("limit", 10),
        ).toString()

        /** A document GET; a document that does not exist is the defaults. */
        private fun get(url: String, token: String): String? {
            val c = URL(url).openConnection() as HttpURLConnection
            c.connectTimeout = 20_000
            c.readTimeout = 20_000
            c.setRequestProperty("Authorization", "Bearer $token")
            return c.use { if (it.responseCode == 404) null else it.body() }
        }

        private fun post(url: String, body: String, token: String): String {
            val c = URL(url).openConnection() as HttpURLConnection
            c.connectTimeout = 20_000
            c.readTimeout = 20_000
            c.requestMethod = "POST"
            c.doOutput = true
            c.setRequestProperty("Authorization", "Bearer $token")
            c.setRequestProperty("Content-Type", "application/json")
            c.outputStream.use { it.write(body.toByteArray()) }
            return c.use { it.body() }
        }

        private fun HttpURLConnection.body(): String {
            if (responseCode !in 200..299) throw IllegalStateException("HTTP $responseCode")
            return inputStream.bufferedReader().use { it.readText() }
        }

        private inline fun <T> HttpURLConnection.use(block: (HttpURLConnection) -> T): T =
            try { block(this) } finally { disconnect() }

        private fun str(f: JSONObject, k: String): String? =
            f.optJSONObject(k)?.takeIf { it.has("stringValue") }?.optString("stringValue")

        /**
         * **The featured letter** (screens/widget.md §Data): the newest record whose
         * `kind` is not `scripture`, whose `status` is neither `empty` nor `error`, and
         * whose `subject` is a non-empty string. Reduced to what the widget draws.
         * A runQuery answer carrying an error is a failed read, never an empty one.
         */
        private fun featured(rows: JSONArray): JSONObject? {
            for (i in 0 until rows.length()) {
                val item = rows.getJSONObject(i)
                if (item.has("error")) throw IllegalStateException("runQuery refused")
                val doc = item.optJSONObject("document") ?: continue
                val f = doc.optJSONObject("fields") ?: continue
                if (str(f, "kind") == "scripture") continue
                val status = str(f, "status") ?: ""
                if (status == "empty" || status == "error") continue
                val subject = str(f, "subject")?.takeIf { it.isNotBlank() } ?: continue
                val contents = f.optJSONObject("contents")?.optJSONObject("arrayValue")?.optJSONArray("values")
                val passages = JSONArray()
                if (contents != null) {
                    for (j in 0 until contents.length()) {
                        val m = contents.getJSONObject(j).optJSONObject("mapValue")?.optJSONObject("fields") ?: continue
                        val docId = str(m, "document_id") ?: continue
                        val chunkId = str(m, "chunk_id") ?: continue
                        val source = str(m, "source") ?: ""
                        passages.put(JSONObject().put("title", str(m, "title") ?: source)
                            .put("source", source).put("doc", docId).put("chunk", chunkId))
                    }
                }
                val chunks = f.optJSONObject("chunk_ids")?.optJSONObject("arrayValue")?.optJSONArray("values")
                return JSONObject()
                    .put("subject", subject)
                    .put("at", f.optJSONObject("generated_at")?.optString("timestampValue"))
                    .put("no", f.optJSONObject("letter_no")?.optString("integerValue")?.toIntOrNull())
                    .put("lede", str(f, "lede")?.takeIf { it.isNotEmpty() })
                    .put("passages", if (contents != null) passages else null)
                    .put("chunks", chunks?.length() ?: if (f.has("chunk_ids")) 0 else null)
                    .put("script", !str(f, "narration_text").isNullOrBlank())
                    // `reading_minutes` (5.109.0, ADR-302): a whole number above 0.
                    .put("minutes", f.optJSONObject("reading_minutes")?.optString("integerValue")
                        ?.toIntOrNull()?.takeIf { it > 0 })
            }
            return null
        }

        // ── The views ────────────────────────────────────────────────────────

        private fun link(context: Context, url: String, code: Int): PendingIntent =
            PendingIntent.getActivity(
                context, code,
                Intent(Intent.ACTION_VIEW, Uri.parse(url)).setPackage(context.packageName)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )

        private const val SEARCH = "noteletter://app/search"
        private const val LATEST = "noteletter://app/letters/latest"
        private const val LISTEN = "noteletter://app/letters/latest?listen=1"

        /** `letterTitle`: the subject after *Your NoteLetter —*, else the whole subject. */
        private fun title(subject: String): String {
            val parts = subject.split(" — ")
            val rest = if (parts.size > 1) parts.drop(1).joinToString(" — ") else ""
            return rest.ifEmpty { subject }
        }

        private fun figure(l: JSONObject): String? {
            val n = l.optJSONArray("passages")?.length()
                ?: (if (l.isNull("chunks")) null else l.optInt("chunks"))
                ?: return null
            // `letterMinutes`: the record's `reading_minutes`, else a minute a
            // passage (ADR-299; `n + 1` until 5.106.0).
            val m = if (l.isNull("minutes")) n else l.optInt("minutes")
            return "$n ${if (n == 1) "passage" else "passages"} · ~$m min"
        }

        private fun day(at: String?): String? {
            if (at.isNullOrEmpty()) return null
            val parse = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss", Locale.US).apply { timeZone = TimeZone.getTimeZone("UTC") }
            val date = try { parse.parse(at.take(19)) } catch (_: Exception) { null } ?: return null
            val then = Calendar.getInstance().apply { time = date }
            val now = Calendar.getInstance()
            if (then.get(Calendar.YEAR) == now.get(Calendar.YEAR) &&
                then.get(Calendar.DAY_OF_YEAR) == now.get(Calendar.DAY_OF_YEAR)) return "This morning"
            return SimpleDateFormat("MMM d", Locale.US).format(date)
        }

        private fun views(context: Context, state: State, options: Bundle): RemoteViews {
            val minW = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)
            val minH = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT)
            val small = minW in 1..179
            val large = minH >= 250
            val v = RemoteViews(context.packageName, R.layout.letter_widget)
            v.setOnClickPendingIntent(R.id.nl_body, link(context, LATEST, 1))
            v.setOnClickPendingIntent(R.id.nl_search, link(context, SEARCH, 2))
            v.setOnClickPendingIntent(R.id.nl_listen, link(context, LISTEN, 3))
            v.setViewVisibility(R.id.nl_listen, View.GONE)
            v.setViewVisibility(R.id.nl_passages, View.GONE)
            v.setViewVisibility(R.id.nl_actions, if (small) View.GONE else View.VISIBLE)
            fun message(kicker: String, head: String, deck: String?, search: Boolean) {
                v.setTextViewText(R.id.nl_kicker, kicker.uppercase(Locale.ROOT))
                v.setTextViewText(R.id.nl_day, "")
                v.setTextViewText(R.id.nl_title, head)
                v.setTextViewText(R.id.nl_lede, deck ?: "")
                // widget.md §States: the sentence at every size; only the
                // small size's Search is dropped (the iOS widget's rule).
                v.setViewVisibility(R.id.nl_lede, if (deck != null) View.VISIBLE else View.GONE)
                v.setInt(R.id.nl_lede, "setMaxLines", if (small) 4 else 2)
                v.setTextViewText(R.id.nl_figure, "")
                if (!search) v.setViewVisibility(R.id.nl_actions, View.GONE)
            }
            when (state) {
                is State.SignedOut -> message("NoteLetter", "Sign in to see your letter.", null, false)
                is State.Refused -> message("NoteLetter", "Open the app on the emulator to see your letter.", null, false)
                is State.Unread -> message("The letter", "Your letters could not be read", null, true)
                is State.None -> message("The letter", "No letter yet",
                    "It draws from what’s in your library so far.", true)
                is State.Letter -> {
                    val l = state.letter
                    val no = if (l.isNull("no")) null else l.optInt("no")
                    v.setTextViewText(R.id.nl_kicker,
                        (if (no != null) "The letter · No. $no" else "The letter").uppercase(Locale.ROOT))
                    val d = day(l.optString("at").ifEmpty { null })
                    v.setTextViewText(R.id.nl_day, if (small) "" else (d ?: ""))
                    v.setTextViewText(R.id.nl_title, title(l.getString("subject")))
                    v.setInt(R.id.nl_title, "setMaxLines", if (small) 4 else 2)
                    val lede = if (l.isNull("lede")) null else l.optString("lede")
                    v.setTextViewText(R.id.nl_lede, lede ?: "")
                    v.setInt(R.id.nl_lede, "setMaxLines", if (large) 3 else 2)
                    v.setViewVisibility(R.id.nl_lede, if (lede != null && !small) View.VISIBLE else View.GONE)
                    v.setTextViewText(R.id.nl_figure, figure(l) ?: (if (small) d ?: "" else ""))
                    if (state.readAloud && l.optBoolean("script")) v.setViewVisibility(R.id.nl_listen, View.VISIBLE)
                    val passages = l.optJSONArray("passages")
                    if (large && passages != null && passages.length() > 0) {
                        v.setViewVisibility(R.id.nl_passages, View.VISIBLE)
                        val rows = listOf(R.id.nl_p1, R.id.nl_p2, R.id.nl_p3, R.id.nl_p4, R.id.nl_p5)
                        rows.forEachIndexed { i, row ->
                            if (i >= passages.length()) {
                                v.setViewVisibility(row, View.GONE)
                                return@forEachIndexed
                            }
                            val p = passages.getJSONObject(i)
                            val t = p.optString("title")
                            val s = p.optString("source")
                            val same = t.trim().lowercase(Locale.ROOT) == s.trim().lowercase(Locale.ROOT)
                            val line = String.format(Locale.ROOT, "§ %02d   %s", i + 1, t) +
                                if (same || s.isBlank()) "" else "  ·  ${s.uppercase(Locale.ROOT)}"
                            v.setViewVisibility(row, View.VISIBLE)
                            v.setTextViewText(row, line)
                            val url = Uri.Builder().scheme("noteletter").authority("app")
                                .path("/reader/${p.optString("doc")}")
                                .appendQueryParameter("p", p.optString("chunk")).build().toString()
                            v.setOnClickPendingIntent(row, link(context, url, 10 + i))
                        }
                    }
                }
            }
            return v
        }
    }
}
