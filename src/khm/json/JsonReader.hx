package khm.json;

#if (cpp && !cppia)
import cpp.NativeString;
#end
#if khm_json_strict
import haxe.DynamicAccess;
import haxe.ds.StringMap;
#if js
import js.lib.Object as JsObject;
#end
#end
using StringTools;

@:noCompletion
@:unreflective
class JsonReader {
	public var src:String;
	public var pos:Int;
	public var len:Int;
	public var keyStart:Int;
	public var keyLen:Int;
	public var keyStr:String;

	public inline function new(src:String) {
		this.src = src;
		this.pos = 0;
		this.len = src != null ? src.length : 0;
		this.keyStart = 0;
		this.keyLen = 0;
		this.keyStr = null;
	}

	public function skipWhitespace():Void {
		while (pos < len) {
			final c = src.fastCodeAt(pos);
			if (c > " ".code) {
				break;
			}
			#if khm_json_strict
			if (c != " ".code && c != "\t".code && c != "\r".code && c != "\n".code) {
				die("JSON whitespace");
			}
			#end
			pos++;
		}
	}

	public function finish():Void {
		skipWhitespace();
		if (pos < len) die("end of input");
	}

	public function peek():Int {
		skipWhitespace();
		return pos < len ? src.fastCodeAt(pos) : -1;
	}

	public function allow(c:Int):Bool {
		skipWhitespace();
		if (pos < len && src.fastCodeAt(pos) == c) {
			pos++;
			return true;
		}
		return false;
	}

	public function expect(c:Int):Void {
		skipWhitespace();
		if (pos >= len || src.fastCodeAt(pos) != c) {
			die(String.fromCharCode(c));
		}
		pos++;
	}

	public function startObject():Bool {
		expect("{".code);
		return !allow("}".code);
	}

	public function nextKey():Void {
		skipWhitespace();
		if (pos >= len || src.fastCodeAt(pos) != '"'.code) {
			die('"');
		}
		pos++;
		keyStart = pos;
		keyStr = null;
		while (pos < len) {
			final c = src.fastCodeAt(pos);
			#if khm_json_strict
			if (c < 32) die("escaped control character");
			#end
			if (c == '"'.code) {
				keyLen = pos - keyStart;
				pos++;
				if (pos < len && src.fastCodeAt(pos) == ":".code) {
					pos++;
					return;
				}
				expect(":".code);
				return;
			}
			if (c == "\\".code) {
				keyStr = readEscapedString(keyStart);
				keyLen = keyStr.length;
				expect(":".code);
				return;
			}
			pos++;
		}
		die("closing quote \"");
	}

	public function matchKey(expected:String):Bool {
		if (keyStr != null) {
			return keyStr == expected;
		}
		if (keyLen != expected.length) {
			return false;
		}
		for (i in 0...keyLen) {
			if (src.fastCodeAt(keyStart + i) != expected.fastCodeAt(i)) {
				return false;
			}
		}
		return true;
	}

	public function missingField(seen:Int, names:Array<String>):Void {
		for (i in 0...names.length) {
			if ((seen & (1 << i)) == 0) die('field "${names[i]}"');
		}
	}

	public function nextField():String {
		#if khm_json_strict
		nextKey();
		return keyStr ?? src.substr(keyStart, keyLen);
		#else
		final k = parseString();
		expect(":".code);
		return k;
		#end
	}

	public function hasMoreFields():Bool {
		if (allow(",".code)) {
			return true;
		}
		expect("}".code);
		return false;
	}

	public function startArray():Bool {
		expect("[".code);
		return !allow("]".code);
	}

	public function hasMoreElements():Bool {
		if (allow(",".code)) {
			return true;
		}
		expect("]".code);
		return false;
	}

	public function allowNull():Bool {
		skipWhitespace();
		if (pos + 3 < len && src.fastCodeAt(pos) == "n".code
			&& src.fastCodeAt(pos + 1) == "u".code && src.fastCodeAt(pos + 2) == "l".code
			&& src.fastCodeAt(pos + 3) == "l".code) {
			pos += 4;
			return true;
		}
		return false;
	}

	public function readTag():Null<String> {
		final token = peek();
		if (token == '"'.code) return parseString();
		if (token == "t".code || token == "f".code) return parseBool() ? "true" : "false";
		if (token == "-".code || (token >= "0".code && token <= "9".code)) {
			return Std.string(parseFloat());
		}
		if (allowNull()) return "null";
		skipValue();
		return null;
	}

	public function parseBool():Bool {
		skipWhitespace();
		if (pos + 3 < len && src.fastCodeAt(pos) == "t".code
			&& src.fastCodeAt(pos + 1) == "r".code && src.fastCodeAt(pos + 2) == "u".code
			&& src.fastCodeAt(pos + 3) == "e".code) {
			pos += 4;
			return true;
		}
		if (pos + 4 < len && src.fastCodeAt(pos) == "f".code
			&& src.fastCodeAt(pos + 1) == "a".code && src.fastCodeAt(pos + 2) == "l".code
			&& src.fastCodeAt(pos + 3) == "s".code && src.fastCodeAt(pos + 4) == "e".code) {
			pos += 5;
			return false;
		}
		return die("boolean (true or false)");
	}

	// Use 10.0 in both digit loops. On eval, a Float annotation alone still allows Int overflow.
	function readIntegerPart():Float {
		if (pos >= len) return die("digit");
		var c = src.fastCodeAt(pos);
		if (c < "0".code || c > "9".code) return die("digit");
		var value:Float = c - "0".code;
		pos++;
		if (value == 0) {
			if (pos < len) {
				c = src.fastCodeAt(pos);
				if (c >= "0".code && c <= "9".code) die("number without a leading zero");
			}
			return 0;
		}
		while (pos < len) {
			c = src.fastCodeAt(pos);
			if (c < "0".code || c > "9".code) break;
			value = value * 10.0 + (c - "0".code);
			pos++;
		}
		return value;
	}

	public function parseInt():Int {
		final neg = allow("-".code);
		final start = pos;
		var value = readIntegerPart();
		if (pos < len) {
			final c = src.fastCodeAt(pos);
			if (c == ".".code) return die("integer");
			if (c == "e".code || c == "E".code) {
				pos = start;
				value = parseFloat();
				if (value % 1 != 0) return die("integer");
			}
		}
		if (value > (neg ? 2147483648.0 : 2147483647.0)) return die("signed 32-bit integer");
		return Std.int(neg ? -value : value);
	}

	public function parseUInt():UInt {
		final value = parseFloat();
		if (value < 0 || value > 4294967295.0 || value % 1 != 0) {
			return die("unsigned 32-bit integer");
		}
		// Keep the conversion to Int in range on every target.
		return Std.int(value > 2147483647 ? value - 4294967296.0 : value);
	}

	public function looksLikeFloat():Bool {
		final start = pos;
		var isFloat = false;
		var c = src.fastCodeAt(pos);
		if (c == "-".code) {
			pos++;
		}
		while (pos < len) {
			c = src.fastCodeAt(pos);
			if (c == ".".code || c == "e".code || c == "E".code) {
				isFloat = true;
				break;
			} else if (c < "0".code || c > "9".code) {
				break;
			}
			pos++;
		}
		pos = start;
		return isFloat;
	}

	public function skipString():Void {
		pos = stringEnd(pos);
	}

	#if (cpp && !cppia)
	function findQuote(i:Int):Int {
		// Avoid hxcpp's Dynamic indexOf argument for short keys. Byte offsets
		// match string indices only for single-byte storage.
		final s = src;
		if (i < 0 || untyped s.isUTF16Encoded()) return s.indexOf('"', i);
		final bytes = NativeString.raw(s);
		while (i < s.length) {
			if (bytes[i] == '"'.code) return i;
			i++;
		}
		return -1;
	}
	#else
	inline function findQuote(i:Int):Int
		return src.indexOf('"', i);
	#end

	function stringEnd(i:Int):Int {
		while (true) {
			final quote = findQuote(i);
			if (quote == -1) {
				pos = len;
				return die("closing quote \"");
			}
			// Only an odd number of backslashes escapes the quote.
			var start = quote;
			while (start > i && src.fastCodeAt(start - 1) == "\\".code)
				start--;
			i = quote + 1;
			if (((quote - start) & 1) == 0) return i;
		}
	}

	static final POW10 = [1.0, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11, 1e12, 1e13, 1e14, 1e15, 1e16, 1e17, 1e18, 1e19, 1e20, 1e21, 1e22];

	public function parseFloat():Float {
		final neg = allow("-".code);
		final start = neg ? pos - 1 : pos;
		var value = readIntegerPart();
		var scale = 0.0;
		if (pos < len && src.fastCodeAt(pos) == ".".code) {
			pos++;
			final first = pos;
			while (pos < len) {
				final c = src.fastCodeAt(pos);
				if (c < "0".code || c > "9".code) break;
				value = value * 10.0 + (c - "0".code);
				pos++;
			}
			if (first == pos) die("digits after decimal point");
			scale = first - pos;
		}

		if (pos < len) {
			final c = src.fastCodeAt(pos);
			if (c == "e".code || c == "E".code) {
				pos++;
				final sign = pos < len ? src.fastCodeAt(pos) : -1;
				if (sign == "+".code || sign == "-".code) pos++;
				final first = pos;
				var exponent = 0.0;
				while (pos < len) {
					final digit = src.fastCodeAt(pos);
					if (digit < "0".code || digit > "9".code) break;
					exponent = exponent * 10 + (digit - "0".code);
					pos++;
				}
				if (first == pos) die("exponent digits");
				scale += sign == "-".code ? -exponent : exponent;
			}
		}

		// Integers below 2^53 and powers of ten through 10^22 are exact.
		// Round only once, when applying the scale to the combined digits.
		if (value < 9007199254740992.0 && scale >= -22 && scale <= 22) {
			if (scale < 0) value /= POW10[Std.int(-scale)];
			else if (scale > 0) value *= POW10[Std.int(scale)];
			return neg ? -value : value;
		}

		final result = Std.parseFloat(src.substring(start, pos));
		#if khm_json_strict
		if (!Math.isFinite(result)) die("finite number");
		#end
		return result;
	}

	public function parseDynamic():Dynamic {
		skipWhitespace();
		final start = pos;
		skipValue();
		final raw = src.substring(start, pos);
		return haxe.Json.parse(raw);
	}

	public function parseString():String {
		skipWhitespace();
		if (pos >= len || src.fastCodeAt(pos) != '"'.code) {
			die('"');
		}
		pos++;

		final start = pos;
		while (pos < len) {
			final c = src.fastCodeAt(pos);
			#if khm_json_strict
			if (c < 32) die("escaped control character");
			#end
			if (c == '"'.code) {
				#if cpp
				// hxcpp substring delegates to substr after checking both indices.
				final res = src.substr(start, pos - start);
				#else
				final res = src.substring(start, pos);
				#end
				pos++;
				return res;
			}
			if (c == "\\".code) return readEscapedString(start);
			pos++;
		}
		return die("closing quote \"");
	}

	// Enter at the first backslash. Copy plain spans without decoding them again.
	function readEscapedString(start:Int):String {
		final buf = new StringBuf();
		while (pos < len) {
			final c = src.fastCodeAt(pos);
			#if khm_json_strict
			if (c < 32) die("escaped control character");
			#end
			if (c == '"'.code || c == "\\".code) {
				if (pos > start) buf.addSub(src, start, pos - start);
				pos++;
				if (c == '"'.code) return buf.toString();
				if (pos == len) break;
				final esc = src.fastCodeAt(pos++);
				switch esc {
					case '"'.code, "\\".code, "/".code:
						buf.addChar(esc);
					case "b".code:
						buf.addChar(8);
					case "f".code:
						buf.addChar(12);
					case "n".code:
						buf.addChar(10);
					case "r".code:
						buf.addChar(13);
					case "t".code:
						buf.addChar(9);
					case "u".code:
						#if js
						// JavaScript strings already store the two UTF-16 code units.
						buf.addChar(readHexEscape());
						#else
						addUnicodeEscape(buf);
						#end
					default:
						pos--;
						die("valid escape character");
				}
				start = pos;
			} else {
				pos++;
			}
		}
		return die("closing quote \"");
	}

	#if !js
	function addUnicodeEscape(buf:StringBuf):Void {
		var code = readHexEscape();
		if (code >= 0xD800 && code <= 0xDFFF) {
			final high = code;
			code = 0xFFFD;
			if (high <= 0xDBFF
				&& pos + 1 < len
				&& src.fastCodeAt(pos) == "\\".code
				&& src.fastCodeAt(pos + 1) == "u".code) {
				final next = pos;
				pos += 2;
				final low = readHexEscape();
				if (low >= 0xDC00 && low <= 0xDFFF) {
					code = 0x10000 + ((high - 0xD800) << 10) + (low - 0xDC00);
				} else {
					// Leave an unrelated escape for the next iteration.
					pos = next;
				}
			}
		}

		#if target.unicode
		buf.addChar(code);
		#else
		// On byte-string targets addChar writes a single byte.
		if (code < 0x80) {
			buf.addChar(code);
		} else {
			if (code < 0x800) {
				buf.addChar(0xC0 | (code >> 6));
			} else {
				if (code < 0x10000) {
					buf.addChar(0xE0 | (code >> 12));
				} else {
					buf.addChar(0xF0 | (code >> 18));
					buf.addChar(0x80 | ((code >> 12) & 63));
				}
				buf.addChar(0x80 | ((code >> 6) & 63));
			}
			buf.addChar(0x80 | (code & 63));
		}
		#end
	}
	#end

	function readHexEscape():Int {
		var code = 0;
		for (_ in 0...4) {
			if (pos == len) return die("valid hex unicode escape \\uXXXX");
			final c = src.fastCodeAt(pos);
			final digit = if (c >= "0".code && c <= "9".code) {
				c - "0".code;
			} else if (c >= "a".code && c <= "f".code) {
				c - "a".code + 10;
			} else if (c >= "A".code && c <= "F".code) {
				c - "A".code + 10;
			} else {
				return die("valid hex unicode escape \\uXXXX");
			};
			code = (code << 4) | digit;
			pos++;
		}
		return code;
	}

	#if khm_json_strict
	public function newDynamicAccess<T>():DynamicAccess<T> {
		#if js
		// Treat every JSON key, including "__proto__", as an own property.
		return JsObject.create(null);
		#else
		return {};
		#end
	}

	// Dynamic values go through the target's JSON parser, which can discard
	// duplicate keys. Validate their structure before handing over the slice.
	// A null stack entry represents an array.
	public function skipValue():Void {
		final parents:Array<Null<StringMap<Bool>>> = [];
		while (true) {
			switch peek() {
				case "{".code:
					if (startObject()) {
						final keys = new StringMap<Bool>();
						keys.set(nextField(), true);
						parents.push(keys);
						continue;
					}
				case "[".code:
					if (startArray()) {
						parents.push(null);
						continue;
					}
				case '"'.code:
					parseString();
				case "t".code, "f".code:
					parseBool();
				case "n".code:
					if (!allowNull()) die("null");
				default:
					parseFloat();
			}

			while (true) {
				if (parents.length == 0) return;
				final keys = parents[parents.length - 1];
				if (keys == null) {
					if (hasMoreElements()) break;
				} else if (hasMoreFields()) {
					final key = nextField();
					if (keys.exists(key)) invalidField("duplicate");
					keys.set(key, true);
					break;
				}
				parents.pop();
			}
		}
	}
	#else
	/** Find the end of one value without decoding or validating its contents. **/
	public function skipValue():Void {
		skipWhitespace();
		if (pos >= len) die("value");
		final s = src;
		var i = pos;
		final c = s.fastCodeAt(i++);
		switch c {
			case '"'.code:
				i = stringEnd(i);
			case "{".code, "[".code:
				final close = c == "{".code ? "}".code : "]".code;
				var depth = 1;
				while (i < s.length) {
					final ch = s.fastCodeAt(i++);
					if (ch == '"'.code) {
						i = stringEnd(i);
					} else if (ch < "[".code) {
						// Whitespace, numbers and separators precede all four brackets.
						continue;
					} else if (ch == "{".code || ch == "[".code) {
						depth++;
					} else if ((ch == "}".code || ch == "]".code) && --depth == 0) break;
				}
				if (depth != 0 || s.fastCodeAt(i - 1) != close) {
					pos = i;
					die("closing bracket");
				}
			default:
				if (c != "t".code
					&& c != "f".code
					&& c != "n".code
					&& c != "-".code
					&& (c < "0".code || c > "9".code)) die("value");
				while (i < s.length) {
					final ch = s.fastCodeAt(i);
					if (ch <= " ".code || ch == ",".code || ch == "}".code || ch == "]".code) break;
					i++;
				}
		}
		pos = i;
	}
	#end

	public function parseDate():Date {
		if (peek() == '"'.code) return Date.fromString(parseString());
		return Date.fromTime(parseFloat());
	}

	public function parseBytes():haxe.io.Bytes {
		return haxe.crypto.Base64.decode(parseString());
	}

	public function parseArrayInt():Array<Int> {
		final arr:Array<Int> = [];
		if (startArray()) {
			while (true) {
				arr.push(parseInt());
				if (!hasMoreElements()) break;
			}
		}
		return arr;
	}

	public function parseArrayFloat():Array<Float> {
		final arr:Array<Float> = [];
		if (startArray()) {
			while (true) {
				arr.push(parseFloat());
				if (!hasMoreElements()) break;
			}
		}
		return arr;
	}

	public function parseArrayString():Array<String> {
		final arr:Array<String> = [];
		if (startArray()) {
			while (true) {
				arr.push(parseString());
				if (!hasMoreElements()) break;
			}
		}
		return arr;
	}

	public function parseArrayBool():Array<Bool> {
		final arr:Array<Bool> = [];
		if (startArray()) {
			while (true) {
				arr.push(parseBool());
				if (!hasMoreElements()) break;
			}
		}
		return arr;
	}

	public function parseVectorInt():haxe.ds.Vector<Int> {
		return haxe.ds.Vector.fromArrayCopy(parseArrayInt());
	}

	public function parseVectorFloat():haxe.ds.Vector<Float> {
		return haxe.ds.Vector.fromArrayCopy(parseArrayFloat());
	}

	public function parseVectorString():haxe.ds.Vector<String> {
		return haxe.ds.Vector.fromArrayCopy(parseArrayString());
	}

	public function parseVectorBool():haxe.ds.Vector<Bool> {
		return haxe.ds.Vector.fromArrayCopy(parseArrayBool());
	}

	public function parseStringMapInt():haxe.ds.StringMap<Int> {
		final map = new haxe.ds.StringMap<Int>();
		if (startObject()) {
			while (true) {
				final k = nextField();
				final v = parseInt();
				map.set(k, v);
				if (!hasMoreFields()) break;
			}
		}
		return map;
	}

	public function parseStringMapFloat():haxe.ds.StringMap<Float> {
		final map = new haxe.ds.StringMap<Float>();
		if (startObject()) {
			while (true) {
				final k = nextField();
				final v = parseFloat();
				map.set(k, v);
				if (!hasMoreFields()) break;
			}
		}
		return map;
	}

	public function parseStringMapString():haxe.ds.StringMap<String> {
		final map = new haxe.ds.StringMap<String>();
		if (startObject()) {
			while (true) {
				final k = nextField();
				final v = parseString();
				map.set(k, v);
				if (!hasMoreFields()) break;
			}
		}
		return map;
	}

	public function parseStringMapBool():haxe.ds.StringMap<Bool> {
		final map = new haxe.ds.StringMap<Bool>();
		if (startObject()) {
			while (true) {
				final k = nextField();
				final v = parseBool();
				map.set(k, v);
				if (!hasMoreFields()) break;
			}
		}
		return map;
	}

	public function nextIntKey():Int {
		nextKey();
		final key = keyStr ?? src;
		var i = keyStr == null ? keyStart : 0;
		final end = i + keyLen;
		final negative = key.fastCodeAt(i) == "-".code;
		if (negative) i++;

		// Accept exactly the decimal keys emitted by the writer, including Int.MIN_VALUE.
		if (i < end && keyLen <= 11 && (keyLen == 1 || key.fastCodeAt(i) != "0".code)) {
			var value = 0.0;
			while (i < end) {
				final digit = key.fastCodeAt(i) - "0".code;
				if (digit < 0 || digit > 9) break;
				value = value * 10 + digit;
				i++;
			}
			if (negative) value = -value;
			if (i == end && value >= -2147483648.0 && value <= 2147483647) {
				return Std.int(value);
			}
		}
		pos = keyStart;
		return die("integer map key");
	}

	public function parseIntMapInt():haxe.ds.IntMap<Int> {
		final map = new haxe.ds.IntMap<Int>();
		if (startObject()) {
			while (true) {
				final ik = nextIntKey();
				final v = parseInt();
				map.set(ik, v);
				if (!hasMoreFields()) break;
			}
		}
		return map;
	}

	public function parseIntMapFloat():haxe.ds.IntMap<Float> {
		final map = new haxe.ds.IntMap<Float>();
		if (startObject()) {
			while (true) {
				final ik = nextIntKey();
				final v = parseFloat();
				map.set(ik, v);
				if (!hasMoreFields()) break;
			}
		}
		return map;
	}

	public function parseIntMapString():haxe.ds.IntMap<String> {
		final map = new haxe.ds.IntMap<String>();
		if (startObject()) {
			while (true) {
				final ik = nextIntKey();
				final v = parseString();
				map.set(ik, v);
				if (!hasMoreFields()) break;
			}
		}
		return map;
	}

	public function parseIntMapBool():haxe.ds.IntMap<Bool> {
		final map = new haxe.ds.IntMap<Bool>();
		if (startObject()) {
			while (true) {
				final ik = nextIntKey();
				final v = parseBool();
				map.set(ik, v);
				if (!hasMoreFields()) break;
			}
		}
		return map;
	}

	#if khm_json_strict
	public function mark(seen:Int, bit:Int):Int {
		if ((seen & bit) != 0) invalidField("duplicate");
		return seen | bit;
	}

	public function invalidField(reason:String):Void {
		final key = keyStr ?? src.substr(keyStart, keyLen);
		pos = keyStart - 1;
		error('$reason field "$key"');
	}
	#end

	public function die(expected:String):Dynamic {
		final found = (pos < len) ? '"' + src.charAt(pos) + '" (code ' +
			src.fastCodeAt(pos) + ')' : "end of input";
		return error('expected $expected, found $found');
	}

	function error(message:String):Dynamic {
		var line = 1;
		var lineStart = 0;
		for (i in 0...pos) {
			if (src.fastCodeAt(i) == "\n".code) {
				line++;
				lineStart = i + 1;
			}
		}
		final col = pos - lineStart + 1;
		throw 'JSON parse error at line $line, col $col: $message';
	}
}
