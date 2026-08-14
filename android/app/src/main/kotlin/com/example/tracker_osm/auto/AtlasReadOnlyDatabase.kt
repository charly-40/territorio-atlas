package com.example.tracker_osm.auto

import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** Opens Flutter/sqflite's atlas.db in read-only mode. No INSERT/UPDATE/DELETE paths exist here. */
class AtlasReadOnlyDatabase(private val context: Context) {
    fun loadActiveOperation(): AutoOperationSnapshot {
        val dbFile = context.getDatabasePath("atlas.db")
        if (!dbFile.exists()) return AutoOperationSnapshot(null, null, emptyList(), emptyList(), false)

        return SQLiteDatabase.openDatabase(dbFile.path, null, SQLiteDatabase.OPEN_READONLY).use { db ->
            if (!hasColumn(db, "sessions", "kind")) {
                return@use AutoOperationSnapshot(null, null, emptyList(), emptyList(), true)
            }

            val session = db.rawQuery(
                """
                SELECT id, route, frequency
                FROM sessions
                WHERE end_time IS NULL
                  AND kind = 'tracking'
                  AND substr(start_time, 1, 10) = ?
                ORDER BY start_time DESC
                LIMIT 1
                """.trimIndent(),
                arrayOf(todayIsoDate()),
            ).use { if (it.moveToFirst()) SessionRow(it.int("id"), it.nullableInt("route"), it.nullableInt("frequency")) else null }

            if (session?.route == null || session.frequency == null) {
                return@use AutoOperationSnapshot(null, null, emptyList(), emptyList(), true)
            }

            val clients = readClients(db, session)
            val points = readRoutePoints(db, session.id)
            AutoOperationSnapshot(session.route, session.frequency, clients, points, true)
        }
    }

    private fun readClients(db: SQLiteDatabase, session: SessionRow): List<AutoClient> {
        val visited = db.rawQuery(
            "SELECT client_id FROM session_visits WHERE session_id = ?",
            arrayOf(session.id.toString()),
        ).use { cursor -> buildSet { while (cursor.moveToNext()) add(cursor.getInt(0)) } }

        return db.rawQuery(
            """
            SELECT id, business_name, lat, lng
            FROM clients
            WHERE route = ? AND frequency = ?
            ORDER BY route_order ASC
            """.trimIndent(),
            arrayOf(session.route.toString(), session.frequency.toString()),
        ).use { cursor ->
            buildList {
                while (cursor.moveToNext()) {
                    val id = cursor.int("id")
                    add(
                        AutoClient(
                            id = id,
                            name = cursor.string("business_name"),
                            position = GeoPoint(cursor.double("lat"), cursor.double("lng")),
                            visitStatus = if (id in visited) "Visitado" else "Pendiente",
                            hasSuggestedOrder = false,
                        ),
                    )
                }
            }
        }
    }

    private fun readRoutePoints(db: SQLiteDatabase, sessionId: Int): List<GeoPoint> = db.rawQuery(
        "SELECT lat, lng FROM points WHERE session_id = ? ORDER BY timestamp ASC",
        arrayOf(sessionId.toString()),
    ).use { cursor -> buildList { while (cursor.moveToNext()) add(GeoPoint(cursor.double("lat"), cursor.double("lng"))) } }

    private fun hasColumn(db: SQLiteDatabase, table: String, column: String): Boolean = db.rawQuery(
        "PRAGMA table_info($table)",
        emptyArray(),
    ).use { cursor ->
        while (cursor.moveToNext()) {
            if (cursor.string("name") == column) return@use true
        }
        false
    }

    private fun todayIsoDate(): String = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())

    private data class SessionRow(val id: Int, val route: Int?, val frequency: Int?)

    private fun Cursor.int(name: String) = getInt(getColumnIndexOrThrow(name))
    private fun Cursor.double(name: String) = getDouble(getColumnIndexOrThrow(name))
    private fun Cursor.string(name: String) = getString(getColumnIndexOrThrow(name)) ?: ""
    private fun Cursor.nullableInt(name: String): Int? {
        val index = getColumnIndexOrThrow(name)
        return if (isNull(index)) null else getInt(index)
    }
}
