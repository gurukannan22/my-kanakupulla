package dev.local.finance_app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** The buttons on a payment prompt: a category, Undo and Later. */
class PaymentPromptActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) =
        PaymentPrompt.onAction(context, intent)
}
