package dev.local.finance_app

/**
 * Senders whose payment messages may leave memory. Mirrors `bankSmsSenders`
 * and `paymentAppPackages` in lib/domain/money_message.dart;
 * test/capture_allow_list_test.dart fails when the two drift.
 */
internal object CaptureAllowList {
    val bankSmsSenders = setOf(
        "HDFCBK", "HDFCBN", "ICICIB", "ICICIT", "SBIUPI", "SBIINB", "SBIPSG",
        "CBSSBI", "ATMSBI", "SBICRD", "AXISBK", "AXISBNK", "KOTAKB", "KOTAKBNK",
        "INDUSB", "INDUSIND", "YESBNK", "IDFCFB", "PNBSMS", "BOIIND", "CANBNK",
        "UNIONB", "FEDBNK", "AUBANK", "IOBCHN", "INDBNK", "TNGBNK",
    )

    val paymentAppPackages = setOf(
        "com.google.android.apps.nbu.paisa.user",
        "com.phonepe.app",
        "net.one97.paytm",
        "in.org.npci.upiapp",
        "com.dreamplug.androidapp",
        "in.amazon.mShop.android.shopping",
        "com.snapwork.hdfc",
        "com.hdfcbank.payzapp",
        "com.csam.icici.bank.imobile",
        "com.sbi.lotusintouch",
        "com.sbi.upi",
        "com.axis.mobile",
        "com.msf.kbank.mobile",
        "com.indusind.mobile",
    )

    val mailAppPackages = setOf(
        "com.google.android.gm",
        "com.microsoft.office.outlook",
        "com.yahoo.mobile.client.android.mail",
        "com.samsung.android.email.provider",
        "com.zoho.mail",
        "ch.protonmail.android",
    )

    val mailBankSenders = setOf(
        "hdfc bank",
        "icici bank",
        "state bank of india",
        "sbi",
        "axis bank",
        "kotak mahindra bank",
        "kotak",
        "indusind bank",
        "yes bank",
        "idfc first bank",
        "punjab national bank",
        "pnb",
        "bank of india",
        "canara bank",
        "union bank of india",
        "federal bank",
        "au small finance bank",
        "indian overseas bank",
        "indian bank",
        "tamil nadu grama bank",
    )

    /** Banks that send mail without a sender name. */
    val mailBankAddresses = setOf(
        "credit_cards@icici.bank.in",
        "bankalerts@kotak.bank.in",
        "cbsalerts.sbi@alerts.sbi.bank.in",
        "alerts@hdfcbank.bank.in",
        "alerts@axis.bank.in",
    )

    private val operatorPrefix = Regex("^[A-Z]{2}-")
    private val typeSuffix = Regex("-[A-Z]$")

    /** Same rule as `normaliseSmsSender` in Dart. */
    fun normaliseSmsSender(sender: String): String =
        sender.trim().uppercase().replaceFirst(operatorPrefix, "").replaceFirst(typeSuffix, "")

    fun allowsSms(sender: String?): Boolean =
        sender != null && normaliseSmsSender(sender) in bankSmsSenders

    fun allowsPackage(packageName: String?): Boolean =
        packageName != null && packageName in paymentAppPackages

    fun allowsMailApp(packageName: String?): Boolean =
        packageName != null && packageName in mailAppPackages

    /**
     * Same senders as `mailBank` in Dart: the name starts with a bank, or is a
     * bank's address or the part before its @. Dart then checks which bank.
     */
    fun allowsMailSender(title: String?): Boolean {
        val name = title?.trim()?.lowercase() ?: return false
        return mailBankSenders.any { name == it || name.startsWith("$it ") } ||
            mailBankAddresses.any { name == it || name == it.substringBefore('@') }
    }
}
