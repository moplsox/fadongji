extends Node
## Capture the final viewport, including subtitles and live camera changes.
## One JPEG per video sample. Only the sample sizes and times stay in memory.

signal finished(path: String)
signal failed(reason: String)

const DIRECTORY := "user://movies"
const MAX_SIZE := Vector2i(1280, 720)
const FPS := 24
const TIMESCALE := 24000
const FILE_LIMIT := 1024 * 1024 * 1024
const MINUTE_LIMIT := 15

var recording := false
var last_error := ""
var last_path := ""
var _file: FileAccess
var _path := ""
var _size := Vector2i.ZERO
var _elapsed := 0.0
var _next_frame := 0.0
var _sizes := PackedInt32Array()
var _times := PackedInt32Array()
var _media_start := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)

func toggle() -> void:
	if recording:
		stop()
	else:
		start()

func start() -> bool:
	if recording: return true
	last_error = ""
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		return _fail("录像需要图形窗口。请在游戏窗口中播放剧场。")
	var folder := ProjectSettings.globalize_path(DIRECTORY)
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		return _fail("无法创建录像目录，请检查用户目录的写入权限。")
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	var stem := folder.path_join("Fieldworks-" + stamp)
	_path = stem + ".mov"
	var copy := 1
	while FileAccess.file_exists(_path) or FileAccess.file_exists(_path + ".part"):
		copy += 1
		_path = stem + "-%d.mov" % copy
	_file = FileAccess.open(_path + ".part", FileAccess.WRITE)
	if not _file:
		return _fail("无法写入剧场录像，请检查磁盘空间及用户目录权限。")
	_file.big_endian = true
	_atom("ftyp")
	_file.store_string("qt  ")
	_file.store_32(0x200)
	_file.store_string("qt  ")
	_close_atom(0)
	_media_start = _atom("mdat")
	_sizes.clear()
	_times.clear()
	_elapsed = 0.0
	_next_frame = 0.0
	recording = true
	set_process(true)
	RenderingServer.frame_post_draw.connect(_capture)
	return true

func _process(delta: float) -> void:
	_elapsed += delta

func _capture() -> void:
	if not recording or _elapsed < _next_frame: return
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		_fail("未取得游戏画面，已中止录像。")
		return
	if _sizes.is_empty():
		var scale := minf(1.0, minf(float(MAX_SIZE.x) / image.get_width(), float(MAX_SIZE.y) / image.get_height()))
		_size = Vector2i(Vector2(image.get_size()) * scale).maxi(2)
		_size -= _size % 2
	if image.get_size() != _size:
		# A window resize must never change the video dimensions.
		var fit := minf(float(_size.x) / image.get_width(), float(_size.y) / image.get_height())
		var scaled := Vector2i((Vector2(image.get_size()) * fit).round()).maxi(1)
		image.resize(scaled.x, scaled.y, Image.INTERPOLATE_BILINEAR)
		if scaled != _size:
			var canvas := Image.create(_size.x, _size.y, false, image.get_format())
			canvas.blit_rect(image, Rect2i(Vector2i.ZERO, scaled), (_size - scaled) / 2)
			image = canvas
	var jpeg := image.save_jpg_to_buffer(0.84)
	var offset := _file.get_position()
	_file.store_buffer(jpeg)
	if jpeg.is_empty() or _file.get_error() != OK or _file.get_position() != offset + jpeg.size():
		_fail("录像写入中断，请检查磁盘剩余空间。")
		return
	_sizes.append(jpeg.size())
	# Use actual sample times: if rendering slows down, keep the same pace as
	# the on-screen performance instead of speeding up the exported movie.
	_times.append(0 if _times.is_empty() else roundi(_elapsed * TIMESCALE))
	_next_frame = (floorf(_elapsed * FPS) + 1.0) / FPS
	if _file.get_position() >= FILE_LIMIT or _elapsed >= MINUTE_LIMIT * 60.0:
		stop()

func stop() -> void:
	if not recording: return
	_detach()
	if _sizes.is_empty():
		_fail("录像时间太短，还没有捕获画面。")
		return
	_times.append(maxi(roundi(_elapsed * TIMESCALE), _times[-1] + 1))
	_close_atom(_media_start)
	_write_index()
	_file.flush()
	var expected := _file.get_position()
	var complete := _file.get_error() == OK and _file.get_length() == expected
	_file.close()
	_file = null
	if not complete or DirAccess.rename_absolute(_path + ".part", _path) != OK:
		_fail("录像文件未能保存，请检查磁盘空间及用户目录权限。")
		return
	last_path = _path
	finished.emit(last_path)

func _detach() -> void:
	recording = false
	set_process(false)
	if RenderingServer.frame_post_draw.is_connected(_capture):
		RenderingServer.frame_post_draw.disconnect(_capture)

func _fail(message: String) -> bool:
	_detach()
	if _file:
		_file.close()
		_file = null
	if not _path.is_empty() and FileAccess.file_exists(_path + ".part"):
		DirAccess.remove_absolute(_path + ".part")
	last_error = message
	failed.emit(message)
	return false

func _exit_tree() -> void:
	stop()

# QuickTime uses nested, big-endian atoms. Each atom's size includes its header.
func _atom(kind: String) -> int:
	var start := _file.get_position()
	_file.store_32(0)
	_file.store_string(kind)
	return start

func _close_atom(start: int) -> void:
	var end := _file.get_position()
	_file.seek(start)
	_file.store_32(end - start)
	_file.seek(end)

func _words(values: Array) -> void:
	for value in values: _file.store_32(value)

func _matrix() -> void:
	_words([0x10000, 0, 0, 0, 0x10000, 0, 0, 0, 0x40000000])

func _write_index() -> void:
	var movie := _atom("moov")
	var header := _atom("mvhd")
	var created := int(Time.get_unix_time_from_system()) + 2082844800 # QuickTime epoch, 1904.
	var duration := _times[-1]
	_words([0, created, created, TIMESCALE, duration, 0x10000, 0x01000000, 0, 0])
	_matrix()
	_words([0, 0, 0, 0, 0, 0, 2])
	_close_atom(header)
	var track := _atom("trak")
	header = _atom("tkhd")
	_words([7, created, created, 1, 0, duration, 0, 0, 0, 0])
	_matrix()
	_words([_size.x << 16, _size.y << 16])
	_close_atom(header)
	var media := _atom("mdia")
	header = _atom("mdhd")
	_words([0, created, created, TIMESCALE, duration, 0])
	_close_atom(header)
	header = _atom("hdlr")
	_file.store_32(0)
	_file.store_string("mhlrvide")
	_words([0, 0, 0])
	_file.store_8(5)
	_file.store_string("Video")
	_close_atom(header)
	var info := _atom("minf")
	header = _atom("vmhd")
	_words([1, 0, 0])
	_close_atom(header)
	var data := _atom("dinf")
	header = _atom("dref")
	_words([0, 1, 12])
	_file.store_string("url ")
	_file.store_32(1)
	_close_atom(header)
	_close_atom(data)
	_write_samples()
	for parent in [info, media, track, movie]: _close_atom(parent)

func _write_samples() -> void:
	var table := _atom("stbl")
	var description := _atom("stsd")
	_words([0, 1])
	var jpeg := _atom("jpeg")
	_words([0, 1, 0, 0, 0, 512])
	_file.store_16(_size.x)
	_file.store_16(_size.y)
	_words([72 << 16, 72 << 16, 0])
	_file.store_16(1)
	_file.store_8(4)
	_file.store_string("JPEG")
	for i in 27: _file.store_8(0)
	_file.store_16(24)
	_file.store_16(0xffff)
	_close_atom(jpeg)
	_close_atom(description)
	var count := _sizes.size()
	var entry := _atom("stts")
	_words([0, count])
	for i in count:
		_file.store_32(1)
		_file.store_32(_times[i+1] - _times[i])
	_close_atom(entry)
	# All the JPEGs belong to one contiguous chunk, with variable sample sizes.
	entry = _atom("stsc")
	_words([0, 1, 1, count, 1])
	_close_atom(entry)
	entry = _atom("stsz")
	_words([0, 0, count])
	for size in _sizes: _file.store_32(size)
	_close_atom(entry)
	entry = _atom("stco")
	_words([0, 1, _media_start + 8])
	_close_atom(entry)
	_close_atom(table)
