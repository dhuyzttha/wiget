package com.vocabwidget.android

import android.Manifest
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.AddCircleOutline
import androidx.compose.material.icons.outlined.AutoStories
import androidx.compose.material.icons.outlined.Widgets
import androidx.compose.material.icons.rounded.AddCircle
import androidx.compose.material.icons.rounded.AutoStories
import androidx.compose.material.icons.rounded.Widgets
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.vocabwidget.android.ui.AddVocabScreen
import com.vocabwidget.android.ui.SettingsScreen
import com.vocabwidget.android.ui.VocabListScreen
import com.vocabwidget.android.widget.WidgetUpdater

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            VocabWidgetAppRoot()
        }
    }

    override fun onResume() {
        super.onResume()
        WidgetUpdater.updateAll(this)
    }
}

private val GoldAccent = Color(0xFFF5C238)

private val DarkPalette = darkColorScheme(
    primary = GoldAccent,
    onPrimary = Color(0xFF14161F),
    secondary = Color(0xFF82C8FF),
    background = Color(0xFF0E1118),
    surface = Color(0xFF161A24),
    surfaceVariant = Color(0xFF202636),
    onBackground = Color(0xFFF2F4F8),
    onSurface = Color(0xFFF2F4F8)
)

private val LightPalette = lightColorScheme(
    primary = Color(0xFFC98A00),
    onPrimary = Color.White,
    secondary = Color(0xFF2563EB),
    background = Color(0xFFF5F6FA),
    surface = Color.White,
    surfaceVariant = Color(0xFFEAECEF)
)

@Composable
fun VocabWidgetAppRoot(vm: VocabViewModel = viewModel()) {
    val isDark = isSystemInDarkTheme()
    val state by vm.uiState.collectAsStateWithLifecycle()
    val snackbarHostState = remember { SnackbarHostState() }
    var selectedTab by rememberSaveable { mutableIntStateOf(0) }

    val notifPermissionLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.RequestPermission()
    ) { granted ->
        if (granted) {
            vm.refreshWidgetsNow()
        }
    }

    LaunchedEffect(Unit) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            notifPermissionLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
        }
    }

    LaunchedEffect(Unit) {
        vm.messages.collect { msg ->
            snackbarHostState.currentSnackbarData?.dismiss()
            snackbarHostState.showSnackbar(msg)
        }
    }

    MaterialTheme(colorScheme = if (isDark) DarkPalette else LightPalette) {
        Scaffold(
            snackbarHost = { SnackbarHost(snackbarHostState) },
            bottomBar = {
                NavigationBar {
                    NavigationBarItem(
                        selected = selectedTab == 0,
                        onClick = { selectedTab = 0 },
                        icon = {
                            Icon(
                                if (selectedTab == 0) Icons.Rounded.AutoStories else Icons.Outlined.AutoStories,
                                contentDescription = "Từ vựng"
                            )
                        },
                        label = { Text("Từ vựng") }
                    )
                    NavigationBarItem(
                        selected = selectedTab == 1,
                        onClick = { selectedTab = 1 },
                        icon = {
                            Icon(
                                if (selectedTab == 1) Icons.Rounded.AddCircle else Icons.Outlined.AddCircleOutline,
                                contentDescription = "Thêm từ"
                            )
                        },
                        label = { Text("Thêm từ") }
                    )
                    NavigationBarItem(
                        selected = selectedTab == 2,
                        onClick = { selectedTab = 2 },
                        icon = {
                            Icon(
                                if (selectedTab == 2) Icons.Rounded.Widgets else Icons.Outlined.Widgets,
                                contentDescription = "Widget"
                            )
                        },
                        label = { Text("Widget") }
                    )
                }
            }
        ) { innerPadding ->
            val mod = Modifier.padding(innerPadding)
            when (selectedTab) {
                0 -> VocabListScreen(
                    state = state,
                    modifier = mod,
                    onOpenAdd = { selectedTab = 1 },
                    onSpeak = vm::speak,
                    onNextWord = vm::nextWordNow,
                    onPinWord = vm::pinWordToWidget,
                    onSaveWord = vm::updateWord,
                    onDeleteWord = vm::deleteWord
                )
                1 -> AddVocabScreen(
                    state = state,
                    vm = vm,
                    modifier = mod
                )
                2 -> SettingsScreen(
                    state = state,
                    vm = vm,
                    onRequestNotificationPermission = {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            notifPermissionLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
                        }
                    },
                    modifier = mod
                )
            }
        }
    }
}
