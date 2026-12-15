extends SyntaxHighlighter
## Colors Quill by what each line is: block headers, sections, who's speaking, narration, choices,
## commands and comments. Prose stays plain so dialogue reads like a script.

const COMMANDS := ["give", "take", "set", "clear", "add", "start", "complete", "learn", "journal", "heal", "notify", "shop",
	"warp", "talk", "play", "stop", "save", "quest", "stage", "reward", "end", "if", "else",
	"cutscene", "walk", "run", "face", "turn", "wait", "pause", "fade", "time", "speech", "meanwhile", "wander"]

const C_HEAD := Color("f07a5a")
const C_SECTION := Color("6fb7e8")
const C_SPEAKER := Color("f2d48a")
const C_TEXT := Color("e8dcc8")
const C_NARR := Color("b9a8d8")
const C_CHOICE := Color("9cd3a0")
const C_CMD := Color("d9a35c")
const C_ARG := Color("c8b89a")
const C_STR := Color("9cc77e")
const C_COMMENT := Color("7f8a6e")
const C_COND := Color("e0c070")

func _get_line_syntax_highlighting(line: int) -> Dictionary:
	var text: String = get_text_edit().get_line(line)
	var out := {}
	var s := text.strip_edges(true, false)
	var ind := text.length() - s.length()
	if s == "":
		return out
	if s.begins_with("#"):
		out[0] = {"color": C_COMMENT}
		return out
	if ind == 0 and (s.begins_with("dialogue ") or s.begins_with("quest ") or s.begins_with("on ")):
		out[0] = {"color": C_HEAD}
		var q := text.find("\"")
		if q >= 0:
			out[q] = {"color": C_STR}
		return out
	if s.begins_with("=="):
		out[ind] = {"color": C_SECTION}
		return out
	if s.begins_with(">"):
		out[ind] = {"color": C_NARR}
		return out
	if s.begins_with("*"):
		out[ind] = {"color": C_CHOICE}
		var b := text.find("[")
		var e := text.find("]")
		if b >= 0 and e > b:
			out[b] = {"color": C_COND}
			out[e + 1] = {"color": C_CHOICE}
		return out
	var first := s.get_slice(" ", 0)
	if first in COMMANDS or s.begins_with("->"):
		out[ind] = {"color": C_CMD}
		var sp := text.find(" ", ind)
		if sp >= 0:
			out[sp] = {"color": C_ARG}
		var arrow := text.find("->")
		if arrow >= 0:
			out[arrow] = {"color": C_SECTION}
		var q := text.find("\"")
		if q >= 0:
			out[q] = {"color": C_STR}
		if first == "notify":
			out[sp] = {"color": C_TEXT}
		return out
	var colon := s.find(":")
	if colon > 0 and colon < 40:
		out[ind] = {"color": C_SPEAKER}
		var b := s.find("[")
		if b > 0 and b < colon:
			out[ind + b] = {"color": C_COND}   # [box], [bubble], [isolde]
			out[ind + colon] = {"color": C_SPEAKER}
		out[ind + colon + 1] = {"color": C_TEXT}
		return out
	out[ind] = {"color": C_TEXT}
	return out
