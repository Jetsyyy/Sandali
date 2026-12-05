package com.jethskii.sandali

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver

/**
 * When the user changes the clock or timezone, re-arm every scheduled
 * notification with AlarmManager (same path as after a reboot). The app also
 * recomputes wall-clock alarms in the new timezone the next time it opens.
 */
class TimeChangeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        ScheduledNotificationBootReceiver().onReceive(context, Intent(Intent.ACTION_MY_PACKAGE_REPLACED))
    }
}
