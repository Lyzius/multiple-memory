## Makes a text fit a card: whole, on as many lines as it takes.
##
## The text is wrapped at its spaces and, as long as that is not enough,
## set in a smaller size. Only when a single word is still wider than the
## card at a size that would otherwise stop being readable, the word is
## split - at a syllable, with a hyphen ("Donaudampf-schiff"), never just
## anywhere if it can be helped.
##
## The syllables are found by rule of thumb, not from a dictionary: a
## break goes before a consonant that starts the next syllable ("Do-nau"),
## keeps letters together that are spoken as one ("sch", "ch", "ck", ...)
## and never leaves a single letter alone. Good enough for the names of
## things, which is what cards carry.
class_name CardTextFitter
extends RefCounted

const VOWELS := "aeiouyäöüàáâèéêìíîòóôùúû"
## Letters spoken as one sound, or kept together at a syllable's start.
const CLUSTERS := ["sch", "ch", "ck", "ph", "th", "qu", "st", "sp"]
## Letters a split leaves on either side, at least.
const MIN_PART := 2
## Down to this size the text only shrinks; below it a word that still
## doesn't fit is split instead of shrinking the whole text further.
const READABLE_SIZE := 11

## Returns {"text": String (lines joined by "\n"), "font_size": int} for
## `content` on an area of width x height pixels, set in `font` between
## base_size and min_size. If even the smallest size does not fit, that
## is what is returned - as much as possible stays visible.
static func fit(content: String, font: Font, base_size: int, min_size: int, width: float, height: float) -> Dictionary:
	var size: int = base_size
	while size >= min_size:
		var lines: Array = wrap_lines(content, font, size, width, size <= READABLE_SIZE)
		if not lines.is_empty() and lines.size() * font.get_height(size) <= height:
			return {"text": "\n".join(lines), "font_size": size}
		size -= 1
	return {"text": "\n".join(wrap_lines(content, font, min_size, width, true)), "font_size": min_size}

## `content` as lines no wider than `width`. Words stay whole unless
## allow_split - then one that is wider than a whole line is split at a
## syllable. Returns [] if a word doesn't fit and may not be split.
static func wrap_lines(content: String, font: Font, size: int, width: float, allow_split: bool) -> Array:
	var lines: Array = []
	var current := ""
	for word in content.split(" ", false):
		var candidate: String = word if current == "" else current + " " + word
		if _width(candidate, font, size) <= width:
			current = candidate
			continue
		if current != "":
			lines.append(current)
			current = ""
		var rest: String = word
		while _width(rest, font, size) > width:
			if not allow_split or rest.length() < 2:
				if not allow_split:
					return []
				break
			var cut: int = _split_point(rest, font, size, width)
			var head: String = rest.substr(0, cut)
			lines.append(head if head.ends_with("-") else head + "-")
			rest = rest.substr(cut)
		current = rest
	if current != "":
		lines.append(current)
	return lines

## Where a word may be split: indices i so that word[0, i) and word[i, ..)
## are both sensible parts.
static func break_points(word: String) -> Array:
	var points: Array = []
	var lower: String = word.to_lower()
	var length: int = lower.length()
	for i in range(MIN_PART, length - MIN_PART + 1):
		# An existing hyphen is the best place there is.
		if lower[i - 1] == "-":
			points.append(i)
			continue
		if _is_vowel(lower[i]) or not _has_vowel(lower.substr(0, i)) or _inside_cluster(lower, i):
			continue
		if _starts_syllable(lower, i):
			points.append(i)
	return points

## The last syllable break that still leaves room for the hyphen; without
## any, as many letters as fit.
static func _split_point(word: String, font: Font, size: int, width: float) -> int:
	var best := -1
	for point in break_points(word):
		var head: String = word.substr(0, point)
		if _width(head if head.ends_with("-") else head + "-", font, size) <= width:
			best = point
	if best != -1:
		return best
	var cut := 1
	while cut + 1 < word.length() and _width(word.substr(0, cut + 1) + "-", font, size) <= width:
		cut += 1
	return cut

## A consonant (or a cluster of them) directly followed by a vowel.
static func _starts_syllable(lower: String, index: int) -> bool:
	var consonants := 1
	for cluster in CLUSTERS:
		if lower.substr(index, cluster.length()) == cluster:
			consonants = maxi(consonants, cluster.length())
	var next: int = index + consonants
	return next < lower.length() and _is_vowel(lower[next])

## Whether a cluster begins before `index` and reaches across it.
static func _inside_cluster(lower: String, index: int) -> bool:
	for cluster in CLUSTERS:
		for start in range(maxi(index - cluster.length() + 1, 0), index):
			if lower.substr(start, cluster.length()) == cluster:
				return true
	return false

static func _is_vowel(letter: String) -> bool:
	return VOWELS.contains(letter)

static func _has_vowel(part: String) -> bool:
	for letter in part:
		if _is_vowel(letter):
			return true
	return false

static func _width(text: String, font: Font, size: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
