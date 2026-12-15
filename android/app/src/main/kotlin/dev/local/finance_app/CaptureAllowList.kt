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

    private val operatorPrefix = Regex("^[A-Z]{2}-")
    private val typeSuffix = Regex("-[A-Z]$")

    /** Same rule as `normaliseSmsSender` in Dart. */
    fun normaliseSmsSender(sender: String): String =
        sender.trim().uppercase().replaceFirst(operatorPrefix, "").replaceFirst(typeSuffix, "")

    fun allowsSms(sender: String?): Boolean =
        sender != null && normaliseSmsSender(sender) in bankSmsSenders

    fun allowsPackage(packageName: String?): Boolean =
        packageName != null && packageName in paymentAppPackages
}
