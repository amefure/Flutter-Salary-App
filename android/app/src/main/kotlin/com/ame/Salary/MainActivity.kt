package com.ame.Salary

import android.os.Build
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

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isSupported" -> result.success(Build.VERSION.SDK_INT >= Build.VERSION_CODES.P)
                    "registeredCredentialId" -> result.success(readMarker())
                    "createRestoreCredential" -> {
                        val requestJson = call.argument<String>("requestJson")
                        if (requestJson == null) {
                            result.error("invalid_request", "Missing creation options.", null)
                        } else {
                            lifecycleScope.launch {
                                try {
                                    val manager = CredentialManager.create(this@MainActivity)
                                    val response = try {
                                        manager.createCredential(
                                            this@MainActivity,
                                            CreateRestoreCredentialRequest(requestJson)
                                        )
                                    } catch (_: E2eeUnavailableException) {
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
                                    result.success(
                                        mapOf(
                                            "credentialId" to credential.getString("id"),
                                            "credential" to credential.toString()
                                        )
                                    )
                                } catch (exception: Exception) {
                                    result.error("create_failed", "Unable to create restore credential.", null)
                                }
                            }
                        }
                    }
                    "getRestoreCredential" -> {
                        val requestJson = call.argument<String>("requestJson")
                        if (requestJson == null) {
                            result.error("invalid_request", "Missing authentication options.", null)
                        } else {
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
                                        result.success(null)
                                    } else {
                                        val credentialJson = JSONObject(credential.authenticationResponseJson)
                                        result.success(
                                            mapOf(
                                                "credentialId" to credentialJson.getString("id"),
                                                "credential" to credentialJson.toString()
                                            )
                                        )
                                    }
                                } catch (_: NoCredentialException) {
                                    result.success(null)
                                } catch (exception: Exception) {
                                    result.error("get_failed", "Unable to restore credential.", null)
                                }
                            }
                        }
                    }
                    "markRegistered" -> {
                        val credentialId = call.argument<String>("credentialId")
                        if (credentialId == null) {
                            result.error("invalid_request", "Missing credential ID.", null)
                        } else {
                            try {
                                markerFile().writeText(credentialId)
                                result.success(null)
                            } catch (exception: Exception) {
                                result.error("storage_failed", "Unable to save credential state.", null)
                            }
                        }
                    }
                    "clearRestoreCredential" -> {
                        lifecycleScope.launch {
                            markerFile().delete()
                            try {
                                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                                    CredentialManager.create(this@MainActivity).clearCredentialState(
                                        ClearCredentialStateRequest(
                                            ClearCredentialStateRequest.TYPE_CLEAR_RESTORE_CREDENTIAL
                                        )
                                    )
                                }
                                result.success(null)
                            } catch (exception: Exception) {
                                result.error("clear_failed", "Unable to clear restore credential state.", null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun markerFile(): File = File(noBackupFilesDir, markerFileName)

    private fun readMarker(): String? {
        val file = markerFile()
        return if (file.exists()) file.readText().takeIf(String::isNotBlank) else null
    }
}
