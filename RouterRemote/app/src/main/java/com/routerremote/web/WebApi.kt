package com.routerremote.web

import com.routerremote.service.StreamHub
import org.json.JSONObject
import java.io.File
import java.util.concurrent.ConcurrentHashMap

/** Routes of the built-in web UI: static files, login, status, actions and the /ws stream. */
class WebApi(
    private val assets: (String) -> ByteArray?,
    private val auth: Auth,
    private val hub: StreamHub,
    private val status: () -> JSONObject,
    /** name -> (ok, message) */
    private val actions: (String) -> Pair<Boolean, String>,
    /** Forwards an input event (touch/key/text/…) to the phone. */
    private val input: (type: String, json: JSONObject) -> Unit,
    private val certDir: File,
    private val log: (String) -> Unit,
) : HttpHandler {
    private val staticCache = ConcurrentHashMap<String, ByteArray>()

    override fun handle(req: Request, conn: Connection): Response? {
        val path = req.path
        return when {
            path == "/" -> asset("index.html")
            path.startsWith("/api/") -> api(req, path.removePrefix("/api/"))
            path == "/ws" -> websocket(req, conn)
            path == "/router-remote.crt" -> certificate()
            STATIC.containsKey(path.removePrefix("/")) -> asset(path.removePrefix("/"))
            else -> Response.text(404, "not found")
        }
    }

    private fun asset(name: String): Response {
        val type = STATIC[name] ?: "application/octet-stream"
        val bytes = staticCache[name] ?: (assets(name) ?: return Response.text(404, "not found")).also { staticCache[name] = it }
        return Response(200, type, bytes, mapOf("Cache-Control" to "no-cache"))
    }

    private fun certificate(): Response {
        val f = File(certDir, "tls.crt")
        if (!f.exists()) return Response.text(404, "no certificate")
        return Response(200, "application/x-x509-ca-cert", f.readBytes(),
            mapOf("Content-Disposition" to "attachment; filename=router-remote.crt"))
    }

    private fun token(req: Request): String? =
        req.header("authorization")?.removePrefix("Bearer ")?.trim() ?: req.cookie(COOKIE) ?: req.query["token"]

    private fun ip(req: Request) = req.remote.hostAddress ?: "?"

    private fun sameOrigin(req: Request): Boolean {
        val origin = req.header("origin") ?: return true // non-browser clients
        val host = req.header("host") ?: return false
        return origin.substringAfter("://") == host
    }

    private fun api(req: Request, name: String): Response {
        if (name == "login") {
            if (req.method != "POST") return Response.text(405, "POST only")
            if (!sameOrigin(req)) return Response.json(403, """{"ok":false,"error":"origin"}""")
            val body = try { JSONObject(String(req.body)) } catch (_: Throwable) { JSONObject() }
            return when (val r = auth.login(body.optString("password"), ip(req))) {
                is Auth.LoginResult.Ok -> {
                    log("login ok from ${ip(req)}")
                    val secure = if (req.secure) "; Secure" else ""
                    Response.json(200, JSONObject().put("ok", true).put("token", r.token).toString(),
                        mapOf("Set-Cookie" to "$COOKIE=${r.token}; Path=/; HttpOnly; SameSite=Strict; Max-Age=${Auth.SESSION_MS / 1000}$secure"))
                }
                is Auth.LoginResult.Locked -> Response.json(429, JSONObject().put("ok", false).put("error", "locked").put("seconds", r.seconds).toString())
                Auth.LoginResult.Wrong -> {
                    log("login FAILED from ${ip(req)}")
                    Response.json(401, """{"ok":false,"error":"wrong"}""")
                }
            }
        }
        val tok = token(req)
        if (!auth.valid(tok)) return Response.json(401, """{"ok":false,"error":"auth"}""")
        if (req.method == "POST" && !sameOrigin(req)) return Response.json(403, """{"ok":false,"error":"origin"}""")
        return when (name) {
            "session" -> Response.json(200, """{"ok":true}""")
            "logout" -> {
                auth.logout(tok)
                Response.json(200, """{"ok":true}""", mapOf("Set-Cookie" to "$COOKIE=; Path=/; Max-Age=0"))
            }
            "status" -> Response.json(200, status().toString())
            "action" -> {
                if (req.method != "POST") return Response.text(405, "POST only")
                val a = try { JSONObject(String(req.body)).optString("name") } catch (_: Throwable) { "" }
                val (ok, message) = actions(a)
                Response.json(if (ok) 200 else 500, JSONObject().put("ok", ok).put("message", message).toString())
            }
            else -> Response.json(404, """{"ok":false}""")
        }
    }

    private fun websocket(req: Request, conn: Connection): Response? {
        if (!auth.valid(token(req))) return Response.text(401, "auth")
        if (!sameOrigin(req)) return Response.text(403, "origin")
        val ws = WebSocket.upgrade(req, conn) ?: return Response.text(400, "websocket expected")
        var viewer: StreamHub.Viewer? = null
        ws.readLoop(object : WebSocket.Listener {
            override fun onText(ws: WebSocket, text: String) {
                val j = try { JSONObject(text) } catch (_: Throwable) { return }
                when (val t = j.optString("t")) {
                    "hello" -> if (viewer == null) {
                        viewer = hub.addViewer(ws, j.optString("mode", "h264"))
                        ws.sendText(status().toString())
                    }
                    "touch", "key", "text", "paste", "scroll", "power" -> input(t, j)
                    "quality" -> hub.applyQuality(
                        j.optInt("maxSize", -1).takeIf { it >= 0 }, j.optInt("bitrate", -1).takeIf { it > 0 },
                        j.optInt("fps", -1).takeIf { it > 0 }, if (j.has("adaptive")) j.optBoolean("adaptive") else null,
                    )
                    "keyframe" -> viewer?.let { hub.viewerWantsKey(it) }
                    "ping" -> ws.sendText(JSONObject().put("t", "pong").put("ts", j.opt("ts")).toString())
                    "status" -> ws.sendText(status().toString())
                }
            }

            override fun onClose(ws: WebSocket) { viewer?.let { hub.removeViewer(it) } }
        })
        return null
    }

    companion object {
        const val COOKIE = "rr_session"
        val STATIC = mapOf(
            "index.html" to "text/html; charset=utf-8",
            "app.js" to "text/javascript; charset=utf-8",
            "fmp4.js" to "text/javascript; charset=utf-8",
            "style.css" to "text/css; charset=utf-8",
            "icon.svg" to "image/svg+xml",
            "manifest.webmanifest" to "application/manifest+json",
        )
    }
}
