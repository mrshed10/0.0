package com.hotspotguard.data

import android.content.Context
import androidx.room.Dao
import androidx.room.Database
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.Query
import androidx.room.Room
import androidx.room.RoomDatabase
import androidx.room.Upsert
import androidx.room.migration.Migration
import androidx.sqlite.db.SupportSQLiteDatabase
import kotlinx.coroutines.flow.Flow

@Dao
interface DeviceDao {
    @Query("SELECT * FROM devices ORDER BY linkState DESC, lastSeen DESC")
    fun observeAll(): Flow<List<Device>>

    @Query("SELECT * FROM devices WHERE mac = :mac")
    fun observe(mac: String): Flow<Device?>

    @Query("SELECT * FROM devices")
    suspend fun all(): List<Device>

    @Query("SELECT * FROM devices WHERE mac = :mac")
    suspend fun get(mac: String): Device?

    @Query("SELECT * FROM devices WHERE lastIp = :ip LIMIT 1")
    suspend fun byIp(ip: String): Device?

    /** New devices only; never overwrites an existing row (and its user decisions). */
    @Insert(onConflict = OnConflictStrategy.IGNORE)
    suspend fun insertNew(device: Device): Long

    /**
     * Scan results touch only observation columns, never access / expiresAt / nickname, so a
     * user action racing with a scan can't be overwritten by a stale snapshot.
     */
    @Query(
        "UPDATE devices SET lastIp = :ip, linkState = :linkState, ipv6 = :ipv6, hostname = :hostname, " +
            "vendorClass = :vendorClass, lastSeen = :lastSeen, iface = :iface WHERE mac = :mac"
    )
    suspend fun updateObserved(
        mac: String, ip: String, linkState: Int, ipv6: String, hostname: String, vendorClass: String, lastSeen: Long,
        iface: String,
    )

    @Query("UPDATE devices SET linkState = :linkState WHERE mac = :mac")
    suspend fun setLinkState(mac: String, linkState: Int)

    @Query("UPDATE devices SET nickname = :name WHERE mac = :mac")
    suspend fun setNickname(mac: String, name: String)

    @Query("UPDATE devices SET access = :access, expiresAt = :expiresAt, expired = 0 WHERE mac = :mac")
    suspend fun setAccess(mac: String, access: Int, expiresAt: Long?)

    /** Revokes only if the timer is still the expired one (user may have just re-allowed). */
    @Query(
        "UPDATE devices SET access = ${Access.BLOCKED}, expired = 1 WHERE mac = :mac " +
            "AND access = ${Access.ALLOWED} AND expiresAt IS NOT NULL AND expiresAt <= :now"
    )
    suspend fun markExpired(mac: String, now: Long): Int

    @Query("SELECT MIN(expiresAt) FROM devices WHERE access = ${Access.ALLOWED} AND expiresAt IS NOT NULL AND expiresAt > :now")
    suspend fun nextExpiry(now: Long): Long?

    @Query("SELECT * FROM devices WHERE access = ${Access.ALLOWED} AND expiresAt IS NOT NULL AND expiresAt <= :now")
    suspend fun dueExpired(now: Long): List<Device>

    @Query("DELETE FROM devices WHERE mac = :mac")
    suspend fun delete(mac: String)
}

@Dao
interface DomainDao {
    @Query(
        "SELECT * FROM domain_log WHERE mac = :mac AND (:q = '' OR domain LIKE '%' || :q || '%') " +
            "ORDER BY timestamp DESC LIMIT :limit"
    )
    fun observeFor(mac: String, q: String, limit: Int): Flow<List<DomainHit>>

    @Query("SELECT mac, COUNT(*) AS count FROM domain_log GROUP BY mac")
    fun observeCounts(): Flow<List<DomainCount>>

    @Insert(onConflict = OnConflictStrategy.IGNORE)
    suspend fun insertAll(hits: List<DomainHit>)

    @Query("DELETE FROM domain_log WHERE mac = :mac")
    suspend fun clearFor(mac: String)

    @Query("DELETE FROM domain_log")
    suspend fun clearAll()

    @Query("DELETE FROM domain_log WHERE timestamp < :before")
    suspend fun pruneBefore(before: Long)
}

@Dao
interface SettingsDao {
    @Query("SELECT * FROM settings")
    fun observeAll(): Flow<List<SettingEntry>>

    @Query("SELECT * FROM settings")
    suspend fun all(): List<SettingEntry>

    @Upsert
    suspend fun put(entry: SettingEntry)
}

@Database(entities = [Device::class, DomainHit::class, SettingEntry::class], version = 2, exportSchema = true)
abstract class AppDatabase : RoomDatabase() {
    abstract fun devices(): DeviceDao
    abstract fun domains(): DomainDao
    abstract fun settings(): SettingsDao

    companion object {
        /** 1.2.0: remember which tethering interface (wlan0 / eth0 / usb0...) a device was seen on. */
        val MIGRATION_1_2 = object : Migration(1, 2) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE devices ADD COLUMN iface TEXT NOT NULL DEFAULT ''")
            }
        }

        fun build(context: Context): AppDatabase =
            Room.databaseBuilder(context, AppDatabase::class.java, "hotspot_guard.db")
                .addMigrations(MIGRATION_1_2)
                .fallbackToDestructiveMigrationOnDowngrade()
                .build()
    }
}
