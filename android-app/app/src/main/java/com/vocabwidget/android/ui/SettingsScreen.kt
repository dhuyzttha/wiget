package com.vocabwidget.android.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.BatteryChargingFull
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.NotificationsActive
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.RocketLaunch
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.vocabwidget.android.VocabUiState
import com.vocabwidget.android.VocabViewModel
import com.vocabwidget.android.data.CEFRLevel
import com.vocabwidget.android.data.RotationInterval
import com.vocabwidget.android.data.RotationOrder
import com.vocabwidget.android.data.WidgetTheme
import com.vocabwidget.android.widget.OemOptimizationHelper

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun SettingsScreen(
    state: VocabUiState,
    vm: VocabViewModel,
    onRequestNotificationPermission: () -> Unit,
    modifier: Modifier = Modifier
) {
    val context = LocalContext.current
    val settings = state.settings
    var showClearDialog by remember { mutableStateOf(false) }

    LazyColumn(
        modifier = modifier.fillMaxSize(),
        contentPadding = PaddingValues(horizontal = 16.dp, vertical = 14.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        item {
            Text(
                text = "Widget",
                style = MaterialTheme.typography.headlineMedium,
                fontWeight = FontWeight.Bold
            )
        }

        // 1. Multi-select Levels / Categories
        item {
            SectionCard(title = "Nguồn từ hiển thị (chọn nhiều)") {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        text = if (state.activePoolCount == 0)
                            "Nhóm đã chọn chưa có từ — hãy thêm từ"
                        else
                            "Đang xoay vòng ${state.activePoolCount} từ (${settings.selectedLevelsSummary})",
                        style = MaterialTheme.typography.bodySmall,
                        color = if (state.activePoolCount == 0) Color(0xFFF59E0B) else MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.weight(1f)
                    )
                    TextButton(onClick = {
                        vm.updateSettings { it.copy(selectedLevels = CEFRLevel.entries) }
                    }) {
                        Text("Tất cả", fontSize = 12.sp)
                    }
                }

                FlowRow(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    CEFRLevel.entries.forEach { level ->
                        val selected = level in settings.selectedLevels
                        val count = state.levelCounts[level] ?: 0
                        val color = Color(level.badgeColorHex)
                        FilterChip(
                            selected = selected,
                            onClick = { vm.toggleLevelSelection(level) },
                            label = { Text("${level.code} ($count)", fontWeight = FontWeight.SemiBold) },
                            leadingIcon = if (selected) {
                                { Icon(Icons.Rounded.Check, contentDescription = null, modifier = Modifier.size(16.dp)) }
                            } else null,
                            colors = FilterChipDefaults.filterChipColors(
                                selectedContainerColor = color,
                                selectedLabelColor = Color.White,
                                selectedLeadingIconColor = Color.White
                            )
                        )
                    }
                }

                SettingSwitchRow(
                    title = "Ẩn từ đã thuộc",
                    checked = settings.onlyUnmastered,
                    onCheckedChange = { v -> vm.updateSettings { it.copy(onlyUnmastered = v) } }
                )

                SettingSwitchRow(
                    title = "Chỉ hiện từ yêu thích",
                    checked = settings.onlyFavorites,
                    onCheckedChange = { v -> vm.updateSettings { it.copy(onlyFavorites = v) } }
                )
            }
        }

        // 2. Time-based Rotation & Unlock Rotation
        item {
            SectionCard(title = "Lịch đổi từ & Màn hình khoá") {
                Text("Đổi từ tự động sau mỗi (ưu tiên)", style = MaterialTheme.typography.bodyMedium)

                FlowRow(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    RotationInterval.entries.forEach { interval ->
                        FilterChip(
                            selected = settings.intervalMinutes == interval.minutes,
                            onClick = { vm.updateSettings { it.copy(intervalMinutes = interval.minutes) } },
                            label = { Text(interval.title, fontSize = 12.sp) }
                        )
                    }
                }

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    RotationOrder.entries.forEach { order ->
                        FilterChip(
                            selected = settings.rotationOrder == order,
                            onClick = { vm.updateSettings { it.copy(rotationOrder = order) } },
                            label = { Text(order.title) },
                            modifier = Modifier.weight(1f)
                        )
                    }
                }

                HorizontalDivider()

                SettingSwitchRow(
                    title = "Hiển thị thẻ từ trên Màn hình khoá",
                    subtitle = "Im lặng, không kêu/rung — có nút Đổi từ ngay trên màn hình khoá Samsung & Xiaomi",
                    checked = settings.showLockScreenCard,
                    onCheckedChange = { enabled ->
                        if (enabled) onRequestNotificationPermission()
                        vm.updateSettings { it.copy(showLockScreenCard = enabled) }
                    }
                )

                SettingSwitchRow(
                    title = "Đổi từ sau mỗi lần mở khoá máy",
                    subtitle = "Tự động chuyển từ mới ngay khi mở khoá màn hình",
                    checked = settings.rotateOnUnlock,
                    onCheckedChange = { enabled ->
                        if (enabled) onRequestNotificationPermission()
                        vm.updateSettings { it.copy(rotateOnUnlock = enabled) }
                    }
                )
            }
        }

        // 3. Appearance
        item {
            SectionCard(title = "Giao diện Widget (2×2 & 4×2)") {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    WidgetTheme.entries.forEach { theme ->
                        val isSelected = settings.theme == theme
                        Box(
                            modifier = Modifier
                                .size(40.dp)
                                .clip(CircleShape)
                                .background(
                                    Brush.linearGradient(
                                        listOf(Color(theme.bgStartHex), Color(theme.bgEndHex))
                                    )
                                )
                                .border(
                                    width = if (isSelected) 3.dp else 1.dp,
                                    color = Color(theme.meaningColorHex),
                                    shape = CircleShape
                                )
                                .clickable { vm.updateSettings { it.copy(theme = theme) } },
                            contentAlignment = Alignment.Center
                        ) {
                            if (isSelected) {
                                Icon(
                                    Icons.Rounded.Check,
                                    contentDescription = null,
                                    tint = if (theme.isLight) Color.Black else Color.White,
                                    modifier = Modifier.size(18.dp)
                                )
                            }
                        }
                    }
                }

                SettingSwitchRow(
                    title = "Hiển thị phiên âm IPA",
                    checked = settings.showPhonetic,
                    onCheckedChange = { v -> vm.updateSettings { it.copy(showPhonetic = v) } }
                )

                SettingSwitchRow(
                    title = "Hiển thị câu giải thích ngắn",
                    checked = settings.showDetail,
                    onCheckedChange = { v -> vm.updateSettings { it.copy(showDetail = v) } }
                )
            }
        }

        // 4. Samsung & Xiaomi Smoothness & Background Optimizer
        item {
            SectionCard(title = "Tối ưu cho ${OemOptimizationHelper.manufacturerLabel}") {
                Text(
                    text = "Để Samsung (One UI) và Xiaomi (HyperOS / MIUI) luôn đổi từ đúng giờ không bị hệ thống tắt ngầm, hãy cấp quyền Pin không hạn chế.",
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )

                OutlinedButton(
                    onClick = { OemOptimizationHelper.openBatterySettings(context) },
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Icon(Icons.Rounded.BatteryChargingFull, contentDescription = null, modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(6.dp))
                    Text("Mở cài đặt Pin (chọn Không hạn chế)")
                }

                if (OemOptimizationHelper.isXiaomi) {
                    OutlinedButton(
                        onClick = { OemOptimizationHelper.openXiaomiAutostart(context) },
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Icon(Icons.Rounded.RocketLaunch, contentDescription = null, modifier = Modifier.size(18.dp))
                        Spacer(Modifier.width(6.dp))
                        Text("Bật Tự khởi chạy (Xiaomi Autostart)")
                    }
                }

                OutlinedButton(
                    onClick = { OemOptimizationHelper.openAppNotificationSettings(context) },
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Icon(Icons.Rounded.NotificationsActive, contentDescription = null, modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(6.dp))
                    Text("Kiểm tra hiển thị Thông báo Màn hình khoá")
                }
            }
        }

        // 5. Maintenance
        item {
            SectionCard(title = "Hệ thống & Dữ liệu") {
                OutlinedButton(
                    onClick = vm::refreshWidgetsNow,
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Icon(Icons.Rounded.Refresh, contentDescription = null, modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(6.dp))
                    Text("Làm mới Widget ngay")
                }

                OutlinedButton(
                    onClick = vm::enrichExistingLibrary,
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Icon(Icons.Rounded.AutoAwesome, contentDescription = null, modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(6.dp))
                    Text("Bổ sung phiên âm & cách dùng còn thiếu")
                }

                OutlinedButton(
                    onClick = vm::removeDuplicatesNow,
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Icon(Icons.Rounded.AutoAwesome, contentDescription = null, modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(6.dp))
                    Text("Dọn từ trùng lặp")
                }

                TextButton(
                    onClick = { showClearDialog = true },
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Icon(Icons.Rounded.Delete, contentDescription = null, tint = MaterialTheme.colorScheme.error)
                    Spacer(Modifier.width(6.dp))
                    Text("Xoá toàn bộ từ vựng (${state.words.size})", color = MaterialTheme.colorScheme.error)
                }
            }
        }
    }

    if (showClearDialog) {
        AlertDialog(
            onDismissRequest = { showClearDialog = false },
            title = { Text("Xoá tất cả ${state.words.count()} từ vựng?") },
            confirmButton = {
                TextButton(onClick = {
                    showClearDialog = false
                    vm.clearAllWords()
                }) {
                    Text("Xoá toàn bộ", color = MaterialTheme.colorScheme.error)
                }
            },
            dismissButton = {
                TextButton(onClick = { showClearDialog = false }) { Text("Huỷ") }
            }
        )
    }
}

@Composable
private fun SectionCard(
    title: String,
    content: @Composable () -> Unit
) {
    Card(
        modifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(18.dp),
        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface)
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Text(title, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.Bold)
            content()
        }
    }
}

@Composable
private fun SettingSwitchRow(
    title: String,
    subtitle: String? = null,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit
) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(modifier = Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.bodyMedium)
            if (!subtitle.isNullOrBlank()) {
                Text(
                    subtitle,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        }
        Spacer(Modifier.width(12.dp))
        Switch(checked = checked, onCheckedChange = onCheckedChange)
    }
}
