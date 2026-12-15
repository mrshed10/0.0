package com.hotspotguard

import android.app.Application
import com.hotspotguard.core.GuardEngine
import com.hotspotguard.core.Notifier
import com.hotspotguard.data.AppDatabase
import com.hotspotguard.data.SettingsStore
import com.hotspotguard.service.WatchdogWorker

class HotspotGuardApp : Application() {
    lateinit var db: AppDatabase
        private set
    lateinit var engine: GuardEngine
        private set

    override fun onCreate() {
        super.onCreate()
        instance = this
        db = AppDatabase.build(this)
        engine = GuardEngine(this, db, SettingsStore(db.settings()))
        Notifier.createChannels(this)
        WatchdogWorker.schedule(this)
    }

    companion object {
        lateinit var instance: HotspotGuardApp
            private set
    }
}
