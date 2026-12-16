package com.ame.Salary

import android.os.Build
import android.content.pm.ApplicationInfo
import android.util.Log
import androidx.credentials.ClearCredentialStateRequest
import androidx.credentials.CreateRestoreCredentialResponse
import androidx.credentials.CreateRestoreCredentialRequest
import androidx.credentials.CredentialManager
import androidx.credentials.GetCredentialRequest
import androidx.credentials.GetRestoreCredentialOption
import androidx.credentials.RestoreCredential
import androidx.credentials.exceptions.NoCredentialException
import androidx.credentials.exceptions.restorecredential.E2eeUnavailableException
import androidx.lifecycle.lifecycleScope
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import org.json.JSONObject
import kotlinx.coroutines.launch

class MainActivity : FlutterFragmentActivity() {
    private val channelName = "salary/restore_credentials"
    private val markerFileName = "restore_credential_id"

    companion object {
        private const val LOG_TAG = "ZERO_TAP"
        private const val LOG_PREFIX = "[ZERO_TAP]"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isSupported" -> {
                        val supported = Build.VERSION.SDK_INT >= Build.VERSION_CODES.P
                        logDebug("Android API対応=$supported SDK=${Build.VERSION.SDK_INT}")
                        result.success(supported)
                    }
                    "registeredCredentialId" -> {
                        val credentialId = readMarker()
                        logDebug("端末内のcredential登録マーカーあり=${credentialId != null}")
                        result.success(credentialId)
                    }
                    "createRestoreCredential" -> {
                        val requestJson = call.argument<String>("requestJson")
                        if (requestJson == null) {
                            logDebug("credential作成失敗: リクエストオプションなし")
                            result.error("invalid_request", "Missing creation options.", null)
                        } else {
                            logDebug("credential作成を開始")
                            lifecycleScope.launch {
                                try {
                                    val manager = CredentialManager.create(this@MainActivity)
                                    val response = try {
                                        manager.createCredential(
                                            this@MainActivity,
                                            CreateRestoreCredentialRequest(requestJson)
                                        )
                                    } catch (_: E2eeUnavailableException) {
                                        logDebug("E2EE非対応: クラウドバックアップなしで再試行")
                                        manager.createCredential(
                                            this@MainActivity,
                                            CreateRestoreCredentialRequest(
                                                requestJson,
                                                isCloudBackupEnabled = false
                                            )
                                        )
                                    }
                                    val restoreResponse =
                                        response as? CreateRestoreCredentialResponse
                                            ?: error("Unexpected restore credential response.")
                                    val credential = JSONObject(restoreResponse.responseJson)
                                    logDebug("credential作成成功")
                                    result.success(
                                        mapOf(
                                            "credentialId" to credential.getString("id"),
                                            "credential" to credential.toString()
                                        )
                                    )
                                } catch (exception: Exception) {
                                    logFailure("credential作成", exception)
                                    result.error("create_failed", "Unable to create restore credential.", null)
                                }
                            }
                        }
                    }
                    "getRestoreCredential" -> {
                        val requestJson = call.argument<String>("requestJson")
                        if (requestJson == null) {
                            logDebug("credential取得失敗: リクエストオプションなし")
                            result.error("invalid_request", "Missing authentication options.", null)
                        } else {
                            logDebug("端末に復元credentialを要求")
                            lifecycleScope.launch {
                                try {
                                    val manager = CredentialManager.create(this@MainActivity)
                                    val response = manager.getCredential(
                                        this@MainActivity,
                                        GetCredentialRequest(
                                            listOf(GetRestoreCredentialOption(requestJson))
                                        )
                                    )
                                    val credential = response.credential
                                    if (credential !is RestoreCredential) {
                                        logDebug("Restore Credential以外の応答")
                                        result.success(null)
                                    } else {
                                        val credentialJson = JSONObject(credential.authenticationResponseJson)
                                        logDebug("復元credential取得成功")
                                        result.success(
                                            mapOf(
                                                "credentialId" to credentialJson.getString("id"),
                                                "credential" to credentialJson.toString()
                                            )
                                        )
                                    }
                                } catch (_: NoCredentialException) {
                                    logDebug("利用可能な復元credentialなし")
                                    result.success(null)
                                } catch (exception: Exception) {
                                    logFailure("復元credential取得", exception)
                                    result.error("get_failed", "Unable to restore credential.", null)
                                }
                            }
                        }
                    }
                    "markRegistered" -> {
                        val credentialId = call.argument<String>("credentialId")
                        if (credentialId == null) {
                            logDebug("登録マーカー保存失敗: credential IDなし")
                            result.error("invalid_request", "Missing credential ID.", null)
                        } else {
                            try {
                                markerFile().writeText(credentialId)
                                logDebug("端末内の登録マーカーを保存")
                                result.success(null)
                            } catch (exception: Exception) {
                                logFailure("端末内の登録マーカー保存", exception)
                                result.error("storage_failed", "Unable to save credential state.", null)
                            }
                        }
                    }
                    "clearRestoreCredential" -> {
                        lifecycleScope.launch {
                            val markerDeleted = markerFile().delete()
                            logDebug("端末内の登録マーカー削除を実行: 削除済み=$markerDeleted")
                            try {
                                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                                    logDebug("Credential Managerの復元状態を消去")
                                    CredentialManager.create(this@MainActivity).clearCredentialState(
                                        ClearCredentialStateRequest(
                                            ClearCredentialStateRequest.TYPE_CLEAR_RESTORE_CREDENTIAL
                                        )
                                    )
                                    logDebug("Credential Managerの復元状態を消去完了")
                                } else {
                                    logDebug("Credential Managerの消去をスキップ: Android API非対応")
                                }
                                result.success(null)
                            } catch (exception: Exception) {
                                logFailure("Credential Managerの復元状態消去", exception)
                                result.error("clear_failed", "Unable to clear restore credential state.", null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun markerFile(): File = File(noBackupFilesDir, markerFileName)

    private fun logDebug(message: String) {
        if ((applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0) {
            Log.d(LOG_TAG, "$LOG_PREFIX $message")
        }
    }

    private fun logFailure(stage: String, exception: Exception) {
        if ((applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0) {
            Log.w(
                LOG_TAG,
                "$LOG_PREFIX $stage に失敗: 例外=${exception.javaClass.simpleName}",
            )
        }
    }

    private fun readMarker(): String? {
        val file = markerFile()
        return if (file.exists()) file.readText().takeIf(String::isNotBlank) else null
    }
}
