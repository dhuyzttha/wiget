package com.vocabwidget.android.ui

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material.icons.rounded.CloudDownload
import androidx.compose.material.icons.rounded.Description
import androidx.compose.material.icons.rounded.Link
import androidx.compose.material.icons.rounded.SaveAlt
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.vocabwidget.android.VocabUiState
import com.vocabwidget.android.VocabViewModel
import com.vocabwidget.android.data.CEFRLevel
import com.vocabwidget.android.data.VocabParser

private enum class AddTabMode(val title: String) {
    CEFR("Kho B1–C2"),
    MANUAL("Nhập tay"),
    TXT("File .txt")
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AddVocabScreen(
    state: VocabUiState,
    vm: VocabViewModel,
    modifier: Modifier = Modifier
) {
    var mode by remember { mutableStateOf(AddTabMode.CEFR) }

    // CEFR tab state
    var selectedLevel by remember { mutableStateOf(CEFRLevel.B2) }
    var batchSize by remember { mutableIntStateOf(30) }
    var lookupQuery by remember { mutableStateOf("") }
    val onlineProgress by vm.onlineProgress.collectAsStateWithLifecycle()
    val lookedUpWord by vm.lookedUpWord.collectAsStateWithLifecycle()
    val isLookingUp by vm.isLookingUp.collectAsStateWithLifecycle()

    // Manual tab state
    var manualText by remember { mutableStateOf("") }
    var manualLevel by remember { mutableStateOf(CEFRLevel.CUSTOM) }
    val liveParse = remember(manualText, manualLevel) {
        VocabParser.parse(manualText, manualLevel)
    }

    // File .txt tab state
    var fileLevel by remember { mutableStateOf(CEFRLevel.CUSTOM) }
    var remoteUrl by remember { mutableStateOf("") }

    val openTxtLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.OpenDocument()
    ) { uri ->
        if (uri != null) {
            vm.importFromUri(uri, fileLevel)
        }
    }

    val exportTxtLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.CreateDocument("text/plain")
    ) { uri ->
        if (uri != null) {
            vm.exportToUri(uri)
        }
    }

    LazyColumn(
        modifier = modifier.fillMaxSize(),
        contentPadding = PaddingValues(horizontal = 16.dp, vertical = 14.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        item {
            Text(
                text = "Thêm từ",
                style = MaterialTheme.typography.headlineMedium,
                fontWeight = FontWeight.Bold
            )
        }

        item {
            SingleChoiceSegmentedButtonRow(modifier = Modifier.fillMaxWidth()) {
                AddTabMode.entries.forEachIndexed { idx, tab ->
                    SegmentedButton(
                        selected = mode == tab,
                        onClick = { mode = tab },
                        shape = SegmentedButtonDefaults.itemShape(idx, AddTabMode.entries.size),
                        label = { Text(tab.title, maxLines = 1) }
                    )
                }
            }
        }

        when (mode) {
            AddTabMode.CEFR -> {
                item {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        CEFRLevel.onlineLevels.forEach { level ->
                            val isSelected = selectedLevel == level
                            val bg = if (isSelected) Color(level.badgeColorHex) else MaterialTheme.colorScheme.surfaceVariant
                            val fg = if (isSelected) Color.White else MaterialTheme.colorScheme.onSurface
                            Column(
                                modifier = Modifier
                                    .weight(1f)
                                    .clip(RoundedCornerShape(14.dp))
                                    .background(bg)
                                    .clickable { selectedLevel = level }
                                    .padding(vertical = 12.dp),
                                horizontalAlignment = Alignment.CenterHorizontally
                            ) {
                                Text(level.code, color = fg, fontWeight = FontWeight.Bold, fontSize = 16.sp)
                                Text(
                                    "${state.levelCounts[level] ?: 0} từ",
                                    color = fg.copy(alpha = 0.85f),
                                    fontSize = 11.sp
                                )
                            }
                        }
                    }
                }

                item {
                    Card(
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(18.dp),
                        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface)
                    ) {
                        Column(
                            modifier = Modifier.padding(16.dp),
                            verticalArrangement = Arrangement.spacedBy(12.dp)
                        ) {
                            Text(
                                text = selectedLevel.displayTitle,
                                style = MaterialTheme.typography.titleMedium,
                                fontWeight = FontWeight.Bold
                            )

                            Button(
                                onClick = { vm.importCuratedPack(selectedLevel) },
                                modifier = Modifier.fillMaxWidth()
                            ) {
                                Icon(Icons.Rounded.Bolt, contentDescription = null, modifier = Modifier.size(18.dp))
                                Spacer(Modifier.width(6.dp))
                                Text("Nạp nhanh bộ chuẩn ${selectedLevel.code} (${vm.bundledCount(selectedLevel)} từ)")
                            }

                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                listOf(15, 30, 50, 80).forEach { count ->
                                    FilterChip(
                                        selected = batchSize == count,
                                        onClick = { batchSize = count },
                                        label = { Text("$count từ") },
                                        modifier = Modifier.weight(1f)
                                    )
                                }
                            }

                            OutlinedButton(
                                enabled = !onlineProgress.isLoading,
                                onClick = { vm.fetchOnlineWords(selectedLevel, batchSize) },
                                modifier = Modifier.fillMaxWidth()
                            ) {
                                if (onlineProgress.isLoading) {
                                    CircularProgressIndicator(modifier = Modifier.size(16.dp), strokeWidth = 2.dp)
                                    Spacer(Modifier.width(8.dp))
                                    Text("Đang tải ${onlineProgress.completed}/${onlineProgress.total}: ${onlineProgress.currentWord}")
                                } else {
                                    Icon(Icons.Rounded.CloudDownload, contentDescription = null, modifier = Modifier.size(18.dp))
                                    Spacer(Modifier.width(6.dp))
                                    Text("Tự tìm & tải $batchSize từ ${selectedLevel.code} mới trên mạng")
                                }
                            }

                            if (onlineProgress.isLoading && onlineProgress.total > 0) {
                                LinearProgressIndicator(
                                    progress = { onlineProgress.completed.toFloat() / onlineProgress.total.toFloat() },
                                    modifier = Modifier.fillMaxWidth()
                                )
                            }

                            onlineProgress.error?.let { err ->
                                Text(err, color = MaterialTheme.colorScheme.error, style = MaterialTheme.typography.bodySmall)
                            }

                            Text(
                                text = "Nguồn chuẩn uy tín: Oxford 5000 · CEFR-J · Octanove (~9.000+ từ B1–C2). Mọi từ nhập vào đều bắt buộc có phiên âm IPA, cách dùng/ví dụ (Anh hoặc Việt) và tự động xoá trùng.",
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant
                            )
                        }
                    }
                }

                item {
                    Card(
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(18.dp),
                        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface)
                    ) {
                        Column(
                            modifier = Modifier.padding(16.dp),
                            verticalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            Text("Tra nhanh 1 từ bất kỳ", style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold)
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                OutlinedTextField(
                                    value = lookupQuery,
                                    onValueChange = { lookupQuery = it },
                                    placeholder = { Text("vd: Eloquent") },
                                    singleLine = true,
                                    modifier = Modifier.weight(1f)
                                )
                                Button(
                                    enabled = lookupQuery.isNotBlank() && !isLookingUp,
                                    onClick = { vm.lookupSingleWord(lookupQuery, selectedLevel) }
                                ) {
                                    if (isLookingUp) CircularProgressIndicator(modifier = Modifier.size(16.dp), strokeWidth = 2.dp)
                                    else Text("Tra")
                                }
                            }

                            lookedUpWord?.let { found ->
                                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                    Text(found.formattedHeadword, fontWeight = FontWeight.Bold)
                                    if (found.phonetic.isNotBlank()) {
                                        Text(
                                            found.phonetic,
                                            style = MaterialTheme.typography.bodySmall,
                                            color = MaterialTheme.colorScheme.onSurfaceVariant
                                        )
                                    }
                                    Text(found.meaning, color = MaterialTheme.colorScheme.primary, fontWeight = FontWeight.SemiBold)
                                    if (found.detail.isNotBlank()) {
                                        Text(found.detail, style = MaterialTheme.typography.bodySmall)
                                    }
                                    Button(
                                        onClick = {
                                            vm.addParsedWords(listOf(found))
                                            vm.clearLookedUpWord()
                                            lookupQuery = ""
                                        }
                                    ) {
                                        Text("Thêm vào kho")
                                    }
                                }
                            }
                        }
                    }
                }
            }

            AddTabMode.MANUAL -> {
                item {
                    Card(
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(18.dp),
                        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface)
                    ) {
                        Column(
                            modifier = Modifier.padding(16.dp),
                            verticalArrangement = Arrangement.spacedBy(12.dp)
                        ) {
                            LevelChipRow(
                                selected = manualLevel,
                                onSelect = { manualLevel = it }
                            )

                            OutlinedTextField(
                                value = manualText,
                                onValueChange = { manualText = it },
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .height(170.dp),
                                textStyle = MaterialTheme.typography.bodyMedium.copy(fontFamily = FontFamily.Monospace),
                                placeholder = {
                                    Text(
                                        "Eloquent (adj.) : Hùng biện - Diễn đạt lưu loát\nResilient (adj.) : Kiên cường\nUbiquitous (adj.) : Có mặt khắp nơi",
                                        fontFamily = FontFamily.Monospace,
                                        fontSize = 12.sp
                                    )
                                }
                            )

                            Text(
                                text = if (liveParse.words.isNotEmpty())
                                    "Nhận diện hợp lệ: ${liveParse.words.size} từ (tự bổ sung phiên âm IPA & cách dùng nếu còn thiếu)"
                                else
                                    "Cú pháp: Từ vựng ( loại từ ) : nghĩa của từ — có thể thêm /phiên âm/ và - cách dùng (Anh hoặc Việt)",
                                style = MaterialTheme.typography.bodySmall,
                                color = if (liveParse.words.isNotEmpty()) Color(0xFF33B88F) else MaterialTheme.colorScheme.onSurfaceVariant
                            )

                            if (onlineProgress.isLoading) {
                                LinearProgressIndicator(modifier = Modifier.fillMaxWidth())
                            }

                            Button(
                                enabled = liveParse.words.isNotEmpty() && !onlineProgress.isLoading,
                                onClick = {
                                    vm.addParsedWords(liveParse.words)
                                    manualText = ""
                                },
                                modifier = Modifier.fillMaxWidth()
                            ) {
                                Text(if (onlineProgress.isLoading) "Đang bổ sung phiên âm & cách dùng..." else "Lưu vào kho & cập nhật Widget")
                            }
                        }
                    }
                }
            }

            AddTabMode.TXT -> {
                item {
                    Card(
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(18.dp),
                        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface)
                    ) {
                        Column(
                            modifier = Modifier.padding(16.dp),
                            verticalArrangement = Arrangement.spacedBy(12.dp)
                        ) {
                            Text("Nhập từ file .txt trên máy", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                            LevelChipRow(selected = fileLevel, onSelect = { fileLevel = it })

                            Button(
                                enabled = !onlineProgress.isLoading,
                                onClick = { openTxtLauncher.launch(arrayOf("text/plain", "text/*")) },
                                modifier = Modifier.fillMaxWidth()
                            ) {
                                Icon(Icons.Rounded.Description, contentDescription = null, modifier = Modifier.size(18.dp))
                                Spacer(Modifier.width(6.dp))
                                Text(if (onlineProgress.isLoading) "Đang bổ sung phiên âm & cách dùng..." else "Chọn file .txt từ Bộ nhớ máy")
                            }

                            if (onlineProgress.isLoading) {
                                LinearProgressIndicator(modifier = Modifier.fillMaxWidth())
                            }

                            if (state.words.isNotEmpty()) {
                                OutlinedButton(
                                    onClick = { exportTxtLauncher.launch("vocab_export.txt") },
                                    modifier = Modifier.fillMaxWidth()
                                ) {
                                    Icon(Icons.Rounded.SaveAlt, contentDescription = null, modifier = Modifier.size(18.dp))
                                    Spacer(Modifier.width(6.dp))
                                    Text("Xuất kho từ ra file .txt (${state.words.size} từ)")
                                }
                            }
                        }
                    }
                }

                item {
                    Card(
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(18.dp),
                        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface)
                    ) {
                        Column(
                            modifier = Modifier.padding(16.dp),
                            verticalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            Text("Tải file .txt từ đường link", style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold)
                            OutlinedTextField(
                                value = remoteUrl,
                                onValueChange = { remoteUrl = it },
                                placeholder = { Text("https://.../vocab.txt") },
                                singleLine = true,
                                modifier = Modifier.fillMaxWidth()
                            )
                            Button(
                                enabled = remoteUrl.isNotBlank(),
                                onClick = {
                                    vm.importFromUrl(remoteUrl, fileLevel)
                                    remoteUrl = ""
                                },
                                modifier = Modifier.fillMaxWidth()
                            ) {
                                Icon(Icons.Rounded.Link, contentDescription = null, modifier = Modifier.size(18.dp))
                                Spacer(Modifier.width(6.dp))
                                Text("Tải & nhập từ link")
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun LevelChipRow(
    selected: CEFRLevel,
    onSelect: (CEFRLevel) -> Unit
) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        CEFRLevel.entries.forEach { lvl ->
            FilterChip(
                selected = selected == lvl,
                onClick = { onSelect(lvl) },
                label = { Text(lvl.code, fontSize = 11.sp, maxLines = 1) },
                modifier = Modifier.weight(1f)
            )
        }
    }
}
