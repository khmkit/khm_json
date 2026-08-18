package khm.json;

#if !js
import haxe.format.JsonPrinter;
#else
import js.Syntax;
#end

using StringTools;

@:noCompletion
@:unreflective
class JsonWriter {
	public var buf:StringBuf;

	public function new() {
		this.buf = new StringBuf();
	}

	public function add(s:String) {
		buf.add(s);
	}

	public function addChar(c:Int) {
		buf.addChar(c);
	}

	public function writeInt(v:Int) {
		#if cpp
		// Pass a String to StringBuf so hxcpp skips Std.string(Dynamic).
		buf.add("" + v);
		#else
		buf.add(v);
		#end
	}

	public function writeUInt(v:UInt) {
		buf.add((v : Float));
	}

	public function writeFloat(v:Float) {
		if (!Math.isFinite(v)) {
			buf.add("null");
		} else {
			buf.add(v);
		}
	}

	public function writeBool(b:Bool) {
		buf.add(b ? "true" : "false");
	}

	#if js
	public inline function writeString(s:String)
		writeJson(s);

	public inline function writeDynamic(d:Dynamic)
		writeJson(d);

	function writeJson(d:Dynamic) {
		if (d == null) {
			buf.add("null");
			return;
		}
		add(Syntax.code("JSON.stringify({0})", d));
	}
	#else
	public function writeString(s:String) {
		if (s == null) {
			buf.add("null");
			return;
		}

		buf.add('"');
		var start = 0;
		final len = s.length;
		for (i in 0...len) {
			final c = s.fastCodeAt(i);
			switch c {
				case '"'.code:
					if (i > start) buf.addSub(s, start, i - start);
					buf.add('\\"');
					start = i + 1;
				case '\\'.code:
					if (i > start) buf.addSub(s, start, i - start);
					buf.add('\\\\');
					start = i + 1;
				case '\n'.code:
					if (i > start) buf.addSub(s, start, i - start);
					buf.add('\\n');
					start = i + 1;
				case '\r'.code:
					if (i > start) buf.addSub(s, start, i - start);
					buf.add('\\r');
					start = i + 1;
				case '\t'.code:
					if (i > start) buf.addSub(s, start, i - start);
					buf.add('\\t');
					start = i + 1;
				case 8: // \b
					if (i > start) buf.addSub(s, start, i - start);
					buf.add('\\b');
					start = i + 1;
				case 12: // \f
					if (i > start) buf.addSub(s, start, i - start);
					buf.add('\\f');
					start = i + 1;
				default:
					if (c < 32) {
						if (i > start) buf.addSub(s, start, i - start);
						final hex = StringTools.hex(c, 4);
						buf.add('\\u' + hex);
						start = i + 1;
					}
			}
		}
		if (start == 0) {
			buf.add(s);
		} else if (len > start) {
			buf.addSub(s, start, len - start);
		}
		buf.add('"');
	}

	public function writeDynamic(d:Dynamic) {
		if (d == null) {
			buf.add("null");
			return;
		}
		buf.add(JsonPrinter.print(d));
	}
	#end

	public function writeDate(d:Date) {
		if (d == null) {
			buf.add("null");
		} else {
			writeFloat(d.getTime());
		}
	}

	public function writeBytes(b:haxe.io.Bytes) {
		if (b == null) {
			buf.add("null");
		} else {
			writeString(haxe.crypto.Base64.encode(b));
		}
	}

	public function writeArrayInt(arr:Array<Int>) {
		if (arr == null) {
			buf.add("null");
			return;
		}
		buf.add("[");
		final len = arr.length;
		for (i in 0...len) {
			if (i > 0) buf.add(",");
			writeInt(arr[i]);
		}
		buf.add("]");
	}

	public function writeArrayFloat(arr:Array<Float>) {
		if (arr == null) {
			buf.add("null");
			return;
		}
		buf.add("[");
		final len = arr.length;
		for (i in 0...len) {
			if (i > 0) buf.add(",");
			writeFloat(arr[i]);
		}
		buf.add("]");
	}

	public function writeArrayString(arr:Array<String>) {
		if (arr == null) {
			buf.add("null");
			return;
		}
		buf.add("[");
		final len = arr.length;
		for (i in 0...len) {
			if (i > 0) buf.add(",");
			writeString(arr[i]);
		}
		buf.add("]");
	}

	public function writeArrayBool(arr:Array<Bool>) {
		if (arr == null) {
			buf.add("null");
			return;
		}
		buf.add("[");
		final len = arr.length;
		for (i in 0...len) {
			if (i > 0) buf.add(",");
			writeBool(arr[i]);
		}
		buf.add("]");
	}

	public function writeVectorInt(vec:haxe.ds.Vector<Int>) {
		if (vec == null) {
			buf.add("null");
			return;
		}
		buf.add("[");
		final len = vec.length;
		for (i in 0...len) {
			if (i > 0) buf.add(",");
			writeInt(vec[i]);
		}
		buf.add("]");
	}

	public function writeVectorFloat(vec:haxe.ds.Vector<Float>) {
		if (vec == null) {
			buf.add("null");
			return;
		}
		buf.add("[");
		final len = vec.length;
		for (i in 0...len) {
			if (i > 0) buf.add(",");
			writeFloat(vec[i]);
		}
		buf.add("]");
	}

	public function writeVectorString(vec:haxe.ds.Vector<String>) {
		if (vec == null) {
			buf.add("null");
			return;
		}
		buf.add("[");
		final len = vec.length;
		for (i in 0...len) {
			if (i > 0) buf.add(",");
			writeString(vec[i]);
		}
		buf.add("]");
	}

	public function writeVectorBool(vec:haxe.ds.Vector<Bool>) {
		if (vec == null) {
			buf.add("null");
			return;
		}
		buf.add("[");
		final len = vec.length;
		for (i in 0...len) {
			if (i > 0) buf.add(",");
			writeBool(vec[i]);
		}
		buf.add("]");
	}

	public function writeStringMapInt(map:haxe.ds.StringMap<Int>) {
		if (map == null) {
			buf.add("null");
			return;
		}
		buf.add("{");
		var first = true;
		for (k => v in map) {
			if (first) first = false else buf.add(",");
			writeString(k);
			buf.add(":");
			writeInt(v);
		}
		buf.add("}");
	}

	public function writeStringMapFloat(map:haxe.ds.StringMap<Float>) {
		if (map == null) {
			buf.add("null");
			return;
		}
		buf.add("{");
		var first = true;
		for (k => v in map) {
			if (first) first = false else buf.add(",");
			writeString(k);
			buf.add(":");
			writeFloat(v);
		}
		buf.add("}");
	}

	public function writeStringMapString(map:haxe.ds.StringMap<String>) {
		if (map == null) {
			buf.add("null");
			return;
		}
		buf.add("{");
		var first = true;
		for (k => v in map) {
			if (first) first = false else buf.add(",");
			writeString(k);
			buf.add(":");
			writeString(v);
		}
		buf.add("}");
	}

	public function writeStringMapBool(map:haxe.ds.StringMap<Bool>) {
		if (map == null) {
			buf.add("null");
			return;
		}
		buf.add("{");
		var first = true;
		for (k => v in map) {
			if (first) first = false else buf.add(",");
			writeString(k);
			buf.add(":");
			writeBool(v);
		}
		buf.add("}");
	}

	public function writeIntKey(k:Int) {
		buf.add('"');
		writeInt(k);
		buf.add('":');
	}

	public function writeIntMapInt(map:haxe.ds.IntMap<Int>) {
		if (map == null) {
			buf.add("null");
			return;
		}
		buf.add("{");
		var first = true;
		for (k => v in map) {
			if (first) first = false else buf.add(",");
			writeIntKey(k);
			writeInt(v);
		}
		buf.add("}");
	}

	public function writeIntMapFloat(map:haxe.ds.IntMap<Float>) {
		if (map == null) {
			buf.add("null");
			return;
		}
		buf.add("{");
		var first = true;
		for (k => v in map) {
			if (first) first = false else buf.add(",");
			writeIntKey(k);
			writeFloat(v);
		}
		buf.add("}");
	}

	public function writeIntMapString(map:haxe.ds.IntMap<String>) {
		if (map == null) {
			buf.add("null");
			return;
		}
		buf.add("{");
		var first = true;
		for (k => v in map) {
			if (first) first = false else buf.add(",");
			writeIntKey(k);
			writeString(v);
		}
		buf.add("}");
	}

	public function writeIntMapBool(map:haxe.ds.IntMap<Bool>) {
		if (map == null) {
			buf.add("null");
			return;
		}
		buf.add("{");
		var first = true;
		for (k => v in map) {
			if (first) first = false else buf.add(",");
			writeIntKey(k);
			writeBool(v);
		}
		buf.add("}");
	}

	public function get():String {
		return buf.toString();
	}
}
