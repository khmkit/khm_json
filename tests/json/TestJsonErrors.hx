package tests.json;

import khm.Json;
import utest.Assert;
import utest.Test;

typedef StrictUser = {
	id:Int,
	username:String
}

enum EnumWithMultiArgs {
	Point(x:Float, y:Float);
}

typedef RenamedMandatory = {
	@:json("account_id") var id:Int;
}

typedef WithDefaultCount = {
	var id:Int;
	@:default(15) var count:Int;
}

class TestJsonErrors extends Test {
	public function testUnterminatedString() {
		Assert.raises(() -> {
			final s:String = Json.parse('"unclosed string');
		}, String);

		// Truncated string ending on a trailing backslash
		Assert.raises(() -> {
			final s:String = Json.parse("\"truncated\\");
		}, String);
	}

	public function testTrailingBackslashPosition() {
		Assert.exception(() -> {
			final s:String = Json.parse('"abc\\');
		}, String, e -> e.indexOf("line 1, col 6:") >= 0);
		Assert.exception(() -> {
			final obj:StrictUser = Json.parse('{\n"abc\\');
		}, String, e -> e.indexOf("line 2, col 6:") >= 0);
	}

	public function testMissingMandatoryField() {
		Assert.raises(() -> {
			final u:StrictUser = Json.parse('{"id": 1}');
		}, String);

		// Missing mandatory field with @:json rename
		Assert.raises(() -> {
			final r:RenamedMandatory = Json.parse('{"id": 1}');
		}, String);
	}

	public function testMissingMandatoryEnumArg() {
		Assert.raises(() -> {
			final e:EnumWithMultiArgs = Json.parse('{"Point": {"x": 10.0}}');
		}, String);

		Assert.raises(() -> {
			final e:EnumWithMultiArgs = Json.parse('{"Point": {"y": 20.0}}');
		}, String);
	}

	public function testNonIntegerIntMapKey() {
		Assert.raises(() -> {
			final m:haxe.ds.IntMap<String> = Json.parse('{"abc": "val"}');
		}, String);
	}

	public function testNullOnNonNullableTypes() {
		Assert.raises(() -> {
			final a:Array<Int> = Json.parse("null");
		}, String);

		Assert.raises(() -> {
			final m:haxe.ds.StringMap<Int> = Json.parse("null");
		}, String);

		Assert.raises(() -> {
			final u:StrictUser = Json.parse("null");
		}, String);

		Assert.raises(() -> {
			final e:EnumWithMultiArgs = Json.parse("null");
		}, String);
	}

	public function testInvalidTypeExpectation() {
		Assert.raises(() -> {
			final b:Bool = Json.parse('"not_a_bool"');
		}, String);

		Assert.raises(() -> {
			final i:Int = Json.parse('"not_an_int"');
		}, String);

		Assert.raises(() -> {
			final arr:Array<Int> = Json.parse('{"not": "an_array"}');
		}, String);
	}

	public function testInvalidSkippedValueBoundary() {
		for (value in ["", "garbage", '"unfinished', "[1,2", "[{]", "{]"]) {
			Assert.raises(() -> {
				final u:WithDefaultCount = Json.parse('{"id":1,"extra":$value}');
			}, String);
		}
	}

	public function testUnknownFieldContents() {
		#if khm_json_strict
		Assert.raises(() -> {
			final u:WithDefaultCount = Json.parse('{"extra":[1,],"id":1}');
		}, String);
		#else
		final u:WithDefaultCount = Json.parse('{"extra":[1,],"id":1}');
		Assert.equals(1, u.id);
		#end
	}

	public function testMalformedStructures() {
		Assert.raises(() -> {
			final u:StrictUser = Json.parse('{"id": 1 "username": "foo"}'); // missing comma
		}, String);

		Assert.raises(() -> {
			final u:StrictUser = Json.parse('{"id" 1, "username": "foo"}'); // missing colon
		}, String);
	}

	public function testTrailingGarbage() {
		Assert.raises(() -> {
			final i:Int = Json.parse("42 extra");
		}, String);

		Assert.raises(() -> {
			final u:StrictUser = Json.parse('{"id": 1, "username": "alice"} trailing');
		}, String);
	}

	public function testTruncatedExponent() {
		for (value in ["1e", "-1E+", "1e-"]) {
			Assert.raises(() -> {
				final n:Float = Json.parse(value);
			}, String);
			Assert.raises(() -> {
				final n:Int = Json.parse(value);
			}, String);
		}
	}

	public function testFloatAsIntRejection() {
		Assert.raises(() -> {
			final i:Int = Json.parse("1.9");
		}, String);

		Assert.raises(() -> {
			final i:Int = Json.parse("-3.14");
		}, String);
	}

	#if khm_json_strict
	public function testUnescapedControls() {
		for (i in 0...32) {
			final control = String.fromCharCode(i);
			for (prefix in ["", "a\\t"]) {
				final value = prefix + control;
				Assert.raises(() -> {
					final s:String = Json.parse('"$value"');
				}, String);
				Assert.raises(() -> {
					final map:Map<String, Int> = Json.parse('{"$value":1}');
				}, String);
			}
			final decoded:String = Json.parse(Json.stringify(control));
			Assert.equals(control, decoded);
		}
	}
	#end

	public function testInvalidUnicodeAndEscapes() {
		Assert.raises(() -> {
			final s:String = Json.parse("\"\\uZZZZ\"");
		}, String);

		Assert.raises(() -> {
			final s:String = Json.parse("\"\\u12\"");
		}, String);

		Assert.raises(() -> {
			final s:String = Json.parse("\"\\a\"");
		}, String);
	}

	public function testNullInNonNullableDefaultField() {
		Assert.raises(() -> {
			final obj:WithDefaultCount = Json.parse('{"id": 1, "count": null}');
		}, String);

		final objOk:WithDefaultCount = Json.parse('{"id": 1}');
		Assert.equals(1, objOk.id);
		Assert.equals(15, objOk.count);
	}
}
