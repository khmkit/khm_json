package tests.json;

import khm.Json;
import utest.Assert;
import utest.Test;

class TestJsonPrimitives extends Test {
	public function testRootEvaluation() {
		var calls = 0;
		function source() {
			calls++;
			return " [1,2] ";
		}
		final values:Array<Int> = Json.parse(source());
		Assert.equals(1, calls);
		Assert.equals("2", Json.stringify(values[calls++]));
		Assert.equals(2, calls);
		Assert.raises(() -> {
			final invalid:Array<Int> = Json.parse("[1] null");
		}, String);
	}

	public function testIntegers() {
		final i1:Int = Json.parse("42");
		Assert.equals(42, i1);

		final i2:Int = Json.parse("-100");
		Assert.equals(-100, i2);

		final i3:Int = Json.parse("0");
		Assert.equals(0, i3);

		// Number with exponent as int
		final i4:Int = Json.parse("1e3");
		Assert.equals(1000, i4);
	}

	public function testUnsignedIntegers() {
		final max:UInt = 0xffffffff;
		Assert.equals("4294967295", Json.stringify(max));
		final parsed:UInt = Json.parse("4294967295");
		Assert.isTrue(parsed == max);

		final values:Array<UInt> = [0, 0x7fffffff, 0x80000000, max];
		final json = "[0,2147483647,2147483648,4294967295]";
		Assert.equals(json, Json.stringify(values));
		final decoded:Array<UInt> = Json.parse(json);
		Assert.equals(json, Json.stringify(decoded));

		for (value in ["-1", "4294967296", "0.5", "01", "1."]) {
			Assert.raises(() -> {
				final n:UInt = Json.parse(value);
			}, String);
		}
	}

	public function testFloats() {
		final f1:Float = Json.parse("3.14159");
		Assert.isTrue(Math.abs(f1 - 3.14159) < 0.00001);

		final f2:Float = Json.parse("-3.4");
		Assert.isTrue(Math.abs(f2 - (-3.4)) < 0.00001);

		final f3:Float = Json.parse("1.2345");
		Assert.isTrue(Math.abs(f3 - 1.2345) < 0.00001);

		// Scientific notation
		final f4:Float = Json.parse("0.123e+6");
		Assert.isTrue(Math.abs(f4 - 123000.0) < 0.00001);

		final f5:Float = Json.parse("1e-4");
		Assert.isTrue(Math.abs(f5 - 0.0001) < 0.0000001);

		final f6:Float = Json.parse("-1498484919000");
		Assert.equals(-1498484919000.0, f6);
	}

	public function testNumberSyntax() {
		for (value in ["01", "-01", "00", ".5", "-.5", "1.", "1.e2", "+1", "- 1", "1e+"]) {
			Assert.raises(() -> {
				final bad:Float = Json.parse(value);
			}, String);
		}
		Assert.raises(() -> {
			final bad:Array<Float> = Json.parse("[1,00.1]");
		}, String);
	}

	public function testIntRange() {
		final limits:Array<Int> = Json.parse("[-2147483648,2147483647,-0,1e2,-2E+2,-2147483648e0]");
		Assert.same([-2147483648, 2147483647, 0, 100, -200, -2147483648], limits);
		for (value in ["01", "-001", "2147483648", "-2147483649", "3e9", "-2147483649e0", "1e-1", "1e309"]) {
			Assert.raises(() -> {
				final bad:Int = Json.parse(value);
			}, String);
		}
	}

	#if khm_json_strict
	public function testStrictFiniteFloat() {
		Assert.raises(() -> {
			final bad:Float = Json.parse("1e309");
		}, String);
	}

	public function testStrictWhitespace() {
		final text:String = Json.parse(' \t\r\n"ok\\n\\t" ');
		Assert.equals("ok\n\t", text);
		for (json in ['\x0b"ok"', '"ok"\x0c']) {
			Assert.raises(() -> {
				final bad:String = Json.parse(json);
			}, String);
		}
	}
	#end

	public function testDecimalRounding() {
		for (s in ["1.14", "1.36", "-1.59", "114e-2", "1.2345678901234567", "9007199254740993", "5e-324", "1.7976931348623157e308"]) {
			final value:Float = Json.parse(s);
			Assert.isTrue(value == Std.parseFloat(s), s);
		}
		#if khm_json_strict
		for (s in ["1.7976931348623159e308", "-1.7976931348623159e308"]) {
			Assert.raises(() -> {
				final value:Float = Json.parse(s);
			}, String);
			Assert.raises(() -> {
				final data:Dynamic = Json.parse('{"n":$s}');
			}, String);
		}
		#end
	}

	public function testExtremeExponents() {
		final values:Array<Float> = Json.parse("[1e-310, -1E-309, 0e+309, 1e-4294967296, 42]");
		Assert.isTrue(values[0] > 0 && values[0] == Std.parseFloat("1e-310"));
		Assert.isTrue(values[1] < 0 && values[1] == Std.parseFloat("-1e-309"));
		Assert.equals(0.0, values[2]);
		Assert.equals(0.0, values[3]);
		Assert.equals(42.0, values[4]);
	}

	public function testBooleans() {
		final b1:Bool = Json.parse("true");
		Assert.isTrue(b1);

		final b2:Bool = Json.parse("false");
		Assert.isFalse(b2);
	}

	public function testStrings() {
		final s1:String = Json.parse('"hello world"');
		Assert.equals("hello world", s1);

		final s2:String = Json.parse('""');
		Assert.equals("", s2);

		// Backslashes and escapes
		final s3:String = Json.parse('"line1\\nline2\\ttab"');
		Assert.equals("line1\nline2\ttab", s3);

		final s4:String = Json.parse('"\\\\s"');
		Assert.equals("\\s", s4);

		final s5:String = Json.parse('"quote \\" inside"');
		Assert.equals('quote " inside', s5);

		// Unicode escape \uXXXX
		final s6:String = Json.parse('"\\u0041\\u0042\\u0043"');
		Assert.equals("ABC", s6);
	}

	public function testEscapedUnicode() {
		final text:String = Json.parse('"a\\u00e9\\u20ac\\uD83D\\uDE80\\ud834\\udd1eb"');
		Assert.equals("aé€🚀𝄞b", text);
		final obj:{@:json("🚀") var rocket:Int;} = Json.parse('{"\\uD83D\\uDE80":7}');
		Assert.equals(7, obj.rocket);
		Assert.raises(() -> {
			final invalid:String = Json.parse('"\\uD83D\\uDE"');
		}, String);
		#if !js
		final unpaired:String = Json.parse('"\\uD800\\u0041\\uDC00"');
		Assert.equals("�A�", unpaired);
		#end
	}

	public function testNullValues() {
		final n1:Null<Int> = Json.parse("null");
		Assert.isNull(n1);

		final n2:Null<String> = Json.parse("null");
		Assert.isNull(n2);

		final n3:Null<Bool> = Json.parse("null");
		Assert.isNull(n3);
	}

	public function testDynamicAndAny() {
		final d1:Dynamic = Json.parse('{"a": 1, "b": "str"}');
		Assert.equals(1, d1.a);
		Assert.equals("str", d1.b);

		final a1:Any = Json.parse('["hello", 123]');
		final arr:Array<Dynamic> = cast a1;
		Assert.equals(2, arr.length);
		Assert.equals("hello", arr[0]);
		Assert.equals(123, arr[1]);
	}

	#if khm_json_strict
	public function testStrictDynamicValues() {
		final record:{data:Dynamic, id:Int} = Json.parse('{"data":[{},[],{"a":[true,null]},{"a":2}],"id":1}');
		Assert.equals(2, record.data[3].a);
		Assert.equals(1, record.id);
		for (json in ['{"x":0,"x":1}', '[{"a":null,"\\u0061":2}]', '{"x":01}', '[1,]', '{"a":[{}]']) {
			Assert.raises(() -> {
				final bad:Any = Json.parse(json);
			}, String);
		}
		Assert.raises(() -> {
			final bad:{raw:Dynamic} = Json.parse('{"raw":{"\\n":1,"\\u000a":2}}');
		}, String);
	}
	#end
}
