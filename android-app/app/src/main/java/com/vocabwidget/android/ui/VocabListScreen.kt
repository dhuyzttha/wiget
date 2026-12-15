package com.vocabwidget.android.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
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
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.VolumeUp
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.ArrowDropDown
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.PushPin
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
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
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.vocabwidget.android.VocabUiState
import com.vocabwidget.android.data.CEFRLevel
import com.vocabwidget.android.data.VocabWord
import com.vocabwidget.android.data.WidgetSettings

private enum class ListFilter(val label: String) {
    ALL("Tất cả"),
    UNMASTERED("Chưa thuộc"),
    FAVORITES("Yêu thích"),
    B1("Cấp độ B1"),
    B2("Cấp độ B2"),
    C1("Cấp độ C1"),
    C2("Cấp độ C2"),
    CUSTOM("Tự nhập")
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun VocabListScreen(
    state: VocabUiState,
    modifier: Modifier = Modifier,
    onOpenAdd: () -> Unit,
    onSpeak: (String) -> Unit,
    onNextWord: () -> Unit,
    onPinWord: (VocabWord) -> Unit,
    onSaveWord: (VocabWord) -> Unit,
    onDeleteWord: (String) -> Unit
) {
    var searchText by remember { mutableStateOf("") }
    var filter by remember { mutableStateOf(ListFilter.ALL) }
    var filterMenuOpen by remember { mutableStateOf(false) }
    var editingWord by remember { mutableStateOf<VocabWord?>(null) }

    val filteredWords = remember(state.words, searchText, filter) {
        val q = searchText.trim().lowercase()
        state.words.filter { w ->
            val matchFilter = when (filter) {
                ListFilter.ALL -> true
                ListFilter.UNMASTERED -> !w.isMastered
                ListFilter.FAVORITES -> w.isFavorite
                ListFilter.B1 -> w.level == CEFRLevel.B1
                ListFilter.B2 -> w.level == CEFRLevel.B2
                ListFilter.C1 -> w.level == CEFRLevel.C1
                ListFilter.C2 -> w.level == CEFRLevel.C2
                ListFilter.CUSTOM -> w.level == CEFRLevel.CUSTOM
            }
            if (!matchFilter) return@filter false
            if (q.isEmpty()) true
            else w.word.lowercase().contains(q) || w.meaning.lowercase().contains(q)
        }
    }

    LazyColumn(
        modifier = modifier.fillMaxSize(),
        contentPadding = PaddingValues(horizontal = 16.dp, vertical = 14.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        item(key = "header") {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = "VocabWidget",
                    style = MaterialTheme.typography.headlineMedium,
                    fontWeight = FontWeight.Bold
                )
                Spacer(Modifier.weight(1f))
                IconButton(onClick = onOpenAdd) {
                    Icon(Icons.Rounded.Add, contentDescription = "Thêm từ")
                }
            }
        }

        item(key = "hero_widget") {
            HeroWidgetPreviewCard(
                word = state.currentWidgetWord,
                settings = state.settings,
                onSpeak = { onSpeak(state.currentWidgetWord.word) },
                onNext = onNextWord
            )
        }

        item(key = "search_bar") {
            OutlinedTextField(
                value = searchText,
                onValueChange = { searchText = it },
                modifier = Modifier.fillMaxWidth(),
                singleLine = true,
                shape = RoundedCornerShape(14.dp),
                leadingIcon = { Icon(Icons.Rounded.Search, contentDescription = null) },
                placeholder = { Text("Tìm từ tiếng Anh hoặc nghĩa...") }
            )
        }

        item(key = "list_header") {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 4.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = "Kho từ (${filteredWords.size})",
                    style = MaterialTheme.typography.titleSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
                Spacer(Modifier.weight(1f))
                Box {
                    TextButton(onClick = { filterMenuOpen = true }) {
                        Text(filter.label, fontWeight = FontWeight.SemiBold)
                        Icon(Icons.Rounded.ArrowDropDown, contentDescription = null)
                    }
                    DropdownMenu(
                        expanded = filterMenuOpen,
                        onDismissRequest = { filterMenuOpen = false }
                    ) {
                        ListFilter.entries.forEach { option ->
                            DropdownMenuItem(
                                text = { Text(option.label) },
                                onClick = {
                                    filter = option
                                    filterMenuOpen = false
                                }
                            )
                        }
                    }
                }
            }
        }

        if (filteredWords.isEmpty()) {
            item(key = "empty") {
                Card(
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(16.dp),
                    colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface)
                ) {
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(24.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Text("Chưa có từ nào trong mục này", style = MaterialTheme.typography.bodyMedium)
                        Button(onClick = onOpenAdd) {
                            Text("Thêm từ vựng")
                        }
                    }
                }
            }
        } else {
            items(
                items = filteredWords,
                key = { it.id },
                contentType = { "vocab_row" }
            ) { word ->
                MinimalVocabRow(
                    word = word,
                    isOnWidget = word.id == state.currentWidgetWord.id,
                    onClick = { editingWord = word }
                )
            }
        }
    }

    editingWord?.let { current ->
        ModalBottomSheet(onDismissRequest = { editingWord = null }) {
            WordDetailSheetContent(
                word = current,
                isOnWidget = current.id == state.currentWidgetWord.id,
                onSpeak = { onSpeak(current.word) },
                onPin = {
                    onPinWord(current)
                    editingWord = null
                },
                onSave = { updated ->
                    onSaveWord(updated)
                    editingWord = null
                },
                onDelete = {
                    onDeleteWord(current.id)
                    editingWord = null
                }
            )
        }
    }
}

@Composable
private fun HeroWidgetPreviewCard(
    word: VocabWord,
    settings: WidgetSettings,
    onSpeak: () -> Unit,
    onNext: () -> Unit
) {
    val theme = settings.theme
    val brush = Brush.linearGradient(
        listOf(Color(theme.bgStartHex), Color(theme.bgEndHex))
    )
    val buttonBg = if (theme.isLight) Color.Black.copy(alpha = 0.08f) else Color.White.copy(alpha = 0.13f)

    Box(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(22.dp))
            .background(brush)
            .padding(18.dp)
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = "${word.level.code} · ${settings.rotationInterval.title}",
                    color = Color(theme.secondaryColorHex),
                    fontSize = 11.sp,
                    fontWeight = FontWeight.SemiBold
                )
                Spacer(Modifier.weight(1f))

                Surface(
                    onClick = onSpeak,
                    shape = CircleShape,
                    color = buttonBg
                ) {
                    Icon(
                        Icons.AutoMirrored.Rounded.VolumeUp,
                        contentDescription = "Phát âm",
                        tint = Color(theme.wordColorHex),
                        modifier = Modifier
                            .padding(7.dp)
                            .size(16.dp)
                    )
                }

                Spacer(Modifier.width(8.dp))

                Surface(
                    onClick = onNext,
                    shape = RoundedCornerShape(100.dp),
                    color = buttonBg
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 11.dp, vertical = 6.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(4.dp)
                    ) {
                        Icon(
                            Icons.Rounded.Refresh,
                            contentDescription = "Đổi từ",
                            tint = Color(theme.wordColorHex),
                            modifier = Modifier.size(14.dp)
                        )
                        Text(
                            text = "Đổi từ",
                            color = Color(theme.wordColorHex),
                            fontSize = 12.sp,
                            fontWeight = FontWeight.SemiBold
                        )
                    }
                }
            }

            Row(verticalAlignment = Alignment.Bottom) {
                Text(
                    text = word.word,
                    color = Color(theme.wordColorHex),
                    fontSize = 24.sp,
                    fontWeight = FontWeight.Bold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                if (word.partOfSpeech.isNotBlank()) {
                    Spacer(Modifier.width(6.dp))
                    Text(
                        text = "(${word.partOfSpeech})",
                        color = Color(theme.secondaryColorHex),
                        fontSize = 14.sp
                    )
                }
            }

            if (settings.showPhonetic && word.phonetic.isNotBlank()) {
                Text(
                    text = word.phonetic,
                    color = Color(theme.secondaryColorHex),
                    fontSize = 12.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }

            Text(
                text = word.meaning,
                color = Color(theme.meaningColorHex),
                fontSize = 16.sp,
                fontWeight = FontWeight.Bold
            )

            if (settings.showDetail && word.detail.isNotBlank()) {
                Text(
                    text = word.detail,
                    color = Color(theme.detailColorHex),
                    fontSize = 13.sp,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis
                )
            }
        }
    }
}

@Composable
private fun MinimalVocabRow(
    word: VocabWord,
    isOnWidget: Boolean,
    onClick: () -> Unit
) {
    Surface(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .clickable(onClick = onClick),
        color = MaterialTheme.colorScheme.surface,
        tonalElevation = 1.dp
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 14.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = word.word,
                        style = MaterialTheme.typography.titleMedium,
                        fontWeight = FontWeight.SemiBold,
                        textDecoration = if (word.isMastered) TextDecoration.LineThrough else TextDecoration.None,
                        color = if (word.isMastered) MaterialTheme.colorScheme.onSurfaceVariant else MaterialTheme.colorScheme.onSurface,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                    if (word.partOfSpeech.isNotBlank()) {
                        Spacer(Modifier.width(6.dp))
                        Text(
                            text = "(${word.partOfSpeech})",
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                    if (word.phonetic.isNotBlank()) {
                        Spacer(Modifier.width(6.dp))
                        Text(
                            text = word.phonetic,
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.78f),
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                }
                Text(
                    text = word.meaning,
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }

            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                if (word.isFavorite) {
                    Icon(
                        Icons.Rounded.Star,
                        contentDescription = null,
                        tint = Color(0xFFFACC3D),
                        modifier = Modifier.size(16.dp)
                    )
                }
                if (isOnWidget) {
                    Box(
                        modifier = Modifier
                            .size(7.dp)
                            .clip(CircleShape)
                            .background(MaterialTheme.colorScheme.primary)
                    )
                }
                val badgeColor = Color(word.level.badgeColorHex)
                Text(
                    text = word.level.code,
                    color = badgeColor,
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier
                        .clip(RoundedCornerShape(100.dp))
                        .background(badgeColor.copy(alpha = 0.16f))
                        .padding(horizontal = 8.dp, vertical = 3.dp)
                )
            }
        }
    }
}

@Composable
private fun WordDetailSheetContent(
    word: VocabWord,
    isOnWidget: Boolean,
    onSpeak: () -> Unit,
    onPin: () -> Unit,
    onSave: (VocabWord) -> Unit,
    onDelete: () -> Unit
) {
    var wordText by remember(word) { mutableStateOf(word.word) }
    var posText by remember(word) { mutableStateOf(word.partOfSpeech) }
    var phoneticText by remember(word) { mutableStateOf(word.phonetic) }
    var meaningText by remember(word) { mutableStateOf(word.meaning) }
    var detailText by remember(word) { mutableStateOf(word.detail) }
    var isFav by remember(word) { mutableStateOf(word.isFavorite) }
    var isMastered by remember(word) { mutableStateOf(word.isMastered) }
    var confirmDelete by remember { mutableStateOf(false) }

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 20.dp)
            .padding(bottom = 28.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            OutlinedButton(onClick = onSpeak, modifier = Modifier.weight(1f)) {
                Icon(Icons.AutoMirrored.Rounded.VolumeUp, contentDescription = null, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(6.dp))
                Text("Phát âm")
            }
            Button(onClick = onPin, modifier = Modifier.weight(1f)) {
                Icon(Icons.Rounded.PushPin, contentDescription = null, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(6.dp))
                Text(if (isOnWidget) "Đang hiện" else "Lên Widget")
            }
        }

        OutlinedTextField(
            value = wordText,
            onValueChange = { wordText = it },
            label = { Text("Từ tiếng Anh") },
            modifier = Modifier.fillMaxWidth(),
            singleLine = true
        )
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            OutlinedTextField(
                value = posText,
                onValueChange = { posText = it },
                label = { Text("Loại từ") },
                modifier = Modifier.weight(1f),
                singleLine = true
            )
            OutlinedTextField(
                value = phoneticText,
                onValueChange = { phoneticText = it },
                label = { Text("Phiên âm") },
                modifier = Modifier.weight(1.4f),
                singleLine = true
            )
        }
        OutlinedTextField(
            value = meaningText,
            onValueChange = { meaningText = it },
            label = { Text("Nghĩa tiếng Việt") },
            modifier = Modifier.fillMaxWidth(),
            singleLine = true
        )
        OutlinedTextField(
            value = detailText,
            onValueChange = { detailText = it },
            label = { Text("Giải thích ngắn") },
            modifier = Modifier.fillMaxWidth(),
            maxLines = 3
        )

        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text("Yêu thích", modifier = Modifier.weight(1f))
            Switch(checked = isFav, onCheckedChange = { isFav = it })
        }
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text("Đã thuộc", modifier = Modifier.weight(1f))
            Switch(checked = isMastered, onCheckedChange = { isMastered = it })
        }

        HorizontalDivider()

        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            TextButton(onClick = { confirmDelete = true }) {
                Icon(Icons.Rounded.Delete, contentDescription = null, tint = MaterialTheme.colorScheme.error)
                Spacer(Modifier.width(4.dp))
                Text("Xoá", color = MaterialTheme.colorScheme.error)
            }
            Button(
                enabled = wordText.isNotBlank() && meaningText.isNotBlank(),
                onClick = {
                    onSave(
                        word.copy(
                            word = wordText.trim(),
                            partOfSpeech = posText.trim(),
                            phonetic = phoneticText.trim(),
                            meaning = meaningText.trim(),
                            detail = detailText.trim(),
                            isFavorite = isFav,
                            isMastered = isMastered
                        )
                    )
                }
            ) {
                Text("Lưu thay đổi")
            }
        }
        Spacer(Modifier.height(6.dp))
    }

    if (confirmDelete) {
        AlertDialog(
            onDismissRequest = { confirmDelete = false },
            title = { Text("Xoá từ \"${word.word}\"?") },
            confirmButton = {
                TextButton(onClick = {
                    confirmDelete = false
                    onDelete()
                }) {
                    Text("Xoá", color = MaterialTheme.colorScheme.error)
                }
            },
            dismissButton = {
                TextButton(onClick = { confirmDelete = false }) { Text("Huỷ") }
            }
        )
    }
}
