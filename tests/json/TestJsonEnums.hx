package tests.json;

import haxe.ds.Option;
import khm.Json;
import tests.types.CompileCheck;
import utest.Assert;
import utest.Test;

enum SimpleColor {
	Red;
	Green;
	Blue;
}

enum CustomTagEnum {
	@:json("sword_item") Sword;
	@:json("shield_item") Shield;
	@:json("potion_item") Potion;
}

enum abstract StringFruit(String) from String to String {
	var Apple = "apple";
	var Banana = "banana";
	var Orange = "orange";
}

enum abstract IntStatus(Int) from Int to Int {
	var Pending = 0;
	var Active = 1;
	var Done = 2;
}

enum abstract EventType(String) {
	var Login;
	var GetTime;
	var Chat = "message";
}

enum abstract Priority(Int) {
	var Low = -1;
	var High = 1 << 2;
}

private enum abstract Speed(Float) {
	var Half = 0.5;
	var Normal = 1.0;
	var Fraction = 1.14;
}

enum Color {
	Rgb(a:Int, b:Int, c:Int);
	Hsv(hsv:{hue:Float, saturation:Float, value:Float});
	Hsl(value:{hue:Float, saturation:Float, lightness:Float});
	White;
}

typedef EnumStruct = {
	color:SimpleColor,
	tag:CustomTagEnum,
	fruit:StringFruit,
	status:IntStatus
}

typedef ComplexEnumStruct = {
	primary:Color,
	palette:Array<Color>
}

enum JsonAst {
	JNull;
	JBool(b:Bool);
	JNum(n:Float);
	JStr(s:String);
	JArr(items:Array<JsonAst>);
	JObj(fields:haxe.ds.StringMap<JsonAst>);
}

enum TagFieldConflict {
	@:json({kind: "first"}) First(id:Int);
	@:json({other: "second"}) Second(data:{@:json("kind") var value:Int;});
}

enum WrapperTagConflict {
	@:json("kind") Old(n:Int);
	@:json({kind: "new"}) New(n:Int);
}

enum WrapperFieldConflict {
	@:json({kind: "new"}) New(n:Int);
	@:json("n") Old(value:String);
}

enum DuplicateWrapper {
	@:json("same") One(n:Int);
	@:json("same") Two(n:Int);
	@:json({kind: "new"}) New(n:Int);
}

enum DuplicatePayloadKey {
	@:json({kind: "new"}) New(data:{var id:Int; @:json("id") var other:Int;});
}

enum OptionMarker {
	@:json({item: _}) Mark(data:{item:Option<String>});
}

enum ExternalMarkerConflict {
	@:json({item: _}) Flag;
	@:json({kind: "other"}) Other(item:String);
}

enum MixedOptionField {
	@:json({kind: "first"}) First(data:{x:Option<String>});
	@:json({kind: "second"}) Second(x:Option<String>);
}

enum EmptyTag {
	@:json({kind: ""}) Empty;
	@:json({kind: "item"}) Item(id:Int);
	@:json({kind: "other"}) Other(id:Int);
	Legacy(n:Int);
}

enum NullTag {
	@:json({kind: null}) Empty;
	@:json({kind: true}) Enabled;
}

enum TaggedDefault {
	@:json({kind: "item"}) Item(data:{@:default(15) var count:Int;});
}

class TestJsonEnums extends Test {
	public function testConflictingEnumKeys() {
		final field = CompileCheck.error((Json.parse("{}") : TagFieldConflict));
		final tag = CompileCheck.error((Json.parse("{}") : WrapperTagConflict));
		final wrapper = CompileCheck.error((Json.parse("{}") : WrapperFieldConflict));
		final duplicate = CompileCheck.error((Json.parse("{}") : DuplicateWrapper));
		final payload = CompileCheck.error((Json.parse("{}") : DuplicatePayloadKey));
		final writer = CompileCheck.error(Json.stringify(TagFieldConflict.First(1)));
		final marker = CompileCheck.error((Json.parse("{}") : OptionMarker));
		for (error in [field, tag, writer])
			Assert.stringContains('Conflicting JSON key "kind"', error);
		Assert.stringContains('Conflicting JSON key "n"', wrapper);
		Assert.stringContains('Conflicting JSON key "same"', duplicate);
		Assert.stringContains('Duplicate JSON key "id"', payload);
		Assert.stringContains('Option field "item"', marker);
		final external = CompileCheck.error((Json.parse("{}") : ExternalMarkerConflict));
		Assert.stringContains('Conflicting JSON key "item"', external);
	}

	public function testMixedOptionEncoding() {
		final read = CompileCheck.error((Json.parse("{}") : MixedOptionField));
		final write = CompileCheck.error(Json.stringify(MixedOptionField.Second(None)));
		for (msg in [read, write]) Assert.stringContains('Conflicting JSON key "x"', msg);
	}

	public function testMixedEnumKeys() {
		final late:EmptyTag = Json.parse('{"id":7,"k\\u0069nd":"item"}');
		Assert.same(EmptyTag.Item(7), late);
		final values:Array<EmptyTag> = [Legacy(1), Item(3), Other(5), Empty];
		final read:Array<EmptyTag> = Json.parse(Json.stringify(values));
		Assert.same(values, read);
		Assert.raises(() -> {
			final bad:EmptyTag = Json.parse('{"kind":{}}');
		}, String);
	}

	public function testLiteralTags() {
		final empty:NullTag = Json.parse(Json.stringify(NullTag.Empty));
		Assert.equals(Empty, empty);
		final enabled:NullTag = Json.parse(Json.stringify(NullTag.Enabled));
		Assert.equals(Enabled, enabled);
		#if khm_json_strict
		Assert.raises(() -> {
			final bad:NullTag = Json.parse('{"kind":"null"}');
		}, String);
		#end
	}

	public function testTaggedDefault() {
		final missing:TaggedDefault = Json.parse('{"kind":"item"}');
		final present:TaggedDefault = Json.parse('{"count":0,"kind":"item"}');
		Assert.same(TaggedDefault.Item({count: 15}), missing);
		Assert.same(TaggedDefault.Item({count: 0}), present);
	}

	public function testSimpleEnums() {
		final c1:SimpleColor = Json.parse('"Red"');
		Assert.equals(Red, c1);

		final c2:SimpleColor = Json.parse('"Green"');
		Assert.equals(Green, c2);

		final c3:SimpleColor = Json.parse('"Blue"');
		Assert.equals(Blue, c3);
	}

	public function testCustomTagEnums() {
		final t1:CustomTagEnum = Json.parse('"sword_item"');
		Assert.equals(Sword, t1);

		final t2:CustomTagEnum = Json.parse('"shield_item"');
		Assert.equals(Shield, t2);

		final t3:CustomTagEnum = Json.parse('"potion_item"');
		Assert.equals(Potion, t3);
	}

	public function testEnumAbstracts() {
		final f1:StringFruit = Json.parse('"apple"');
		Assert.equals(Apple, f1);

		final f2:StringFruit = Json.parse('"banana"');
		Assert.equals(Banana, f2);

		final s1:IntStatus = Json.parse("0");
		Assert.equals(Pending, s1);

		final s2:IntStatus = Json.parse("1");
		Assert.equals(Active, s2);
	}

	public function testEnumAbstractValues() {
		final events:Array<{type:EventType}> = Json.parse('[{"type":"GetTime"},{"type":"message"}]');
		Assert.equals(GetTime, events[0].type);
		Assert.equals(Chat, events[1].type);
		Assert.equals('"message"', Json.stringify(EventType.Chat));
		Assert.equals("4", Json.stringify(Priority.High));
		final low:Priority = Json.parse("-1");
		Assert.equals(Low, low);
		final item:{level:Priority} = Json.parse('{"level":4}');
		Assert.equals(High, item.level);
		final half:Speed = Json.parse("0.5");
		Assert.equals(Half, half);
		final fraction:Speed = Json.parse(Json.stringify(Speed.Fraction));
		Assert.equals(Fraction, fraction);

		#if khm_json_strict
		Assert.raises(() -> {
			final bad:Speed = Json.parse("1.5");
		}, String);
		Assert.raises(() -> {
			final bad:{type:EventType} = Json.parse('{"type":"Chat"}');
		}, String);
		Assert.raises(() -> {
			final bad:Array<StringFruit> = Json.parse('["apple","pear"]');
		}, String);
		Assert.raises(() -> {
			final bad:Priority = Json.parse("0");
		}, String);
		#else
		final fruit:StringFruit = Json.parse('"pear"');
		final status:IntStatus = Json.parse("3");
		Assert.equals("pear", (fruit : String));
		Assert.equals(3, (status : Int));
		#end
	}

	public function testEnumsInStructuresAndArrays() {
		final json = '{"color":"Red","tag":"sword_item","fruit":"orange","status":2}';
		final s:EnumStruct = Json.parse(json);
		Assert.equals(Red, s.color);
		Assert.equals(Sword, s.tag);
		Assert.equals(Orange, s.fruit);
		Assert.equals(Done, s.status);

		final arrJson = '["apple", "banana", "orange"]';
		final arr:Array<StringFruit> = Json.parse(arrJson);
		Assert.equals(3, arr.length);
		Assert.equals(Apple, arr[0]);
		Assert.equals(Banana, arr[1]);
		Assert.equals(Orange, arr[2]);
	}

	public function testParameterizedEnums() {
		// 1. Rgb (multiple arguments object)
		final rgb:Color = Json.parse('{"Rgb": {"a": 0, "b": 255, "c": 128}}');
		switch rgb {
			case Rgb(a, b, c):
				Assert.equals(0, a);
				Assert.equals(255, b);
				Assert.equals(128, c);
			default:
				Assert.fail("Expected Rgb");
		}

		// 2. Hsv (inlined anonymous argument when arg name equals constructor name)
		final hsv:Color = Json.parse('{"Hsv": {"hue": 120.0, "saturation": 100.0, "value": 80.0}}');
		switch hsv {
			case Hsv(data):
				Assert.equals(120.0, data.hue);
				Assert.equals(100.0, data.saturation);
				Assert.equals(80.0, data.value);
			default:
				Assert.fail("Expected Hsv");
		}

		// 3. Hsl (regular argument object when arg name differs from constructor name)
		final hsl:Color = Json.parse('{"Hsl": {"value": {"hue": 240.0, "saturation": 50.0, "lightness": 60.0}}}');
		switch hsl {
			case Hsl(data):
				Assert.equals(240.0, data.hue);
				Assert.equals(50.0, data.saturation);
				Assert.equals(60.0, data.lightness);
			default:
				Assert.fail("Expected Hsl");
		}

		// 4. White (parameterless from string)
		final whiteStr:Color = Json.parse('"White"');
		switch whiteStr {
			case White:
				Assert.pass();
			default:
				Assert.fail("Expected White");
		}

		// 5. White (parameterless from object wrapper)
		final whiteObj:Color = Json.parse('{"White": null}');
		switch whiteObj {
			case White:
				Assert.pass();
			default:
				Assert.fail("Expected White");
		}
	}

	public function testWrappedEnumFields() {
		final repeated = '{"Rgb":{"a":1,"b":2,"c":3,"a":4}}';
		#if khm_json_strict
		for (json in [
			repeated,
			'{"Rgb":{"a":1,"b":2,"c":3,"extra":4}}',
			'{"White":null,"White":null}',
			'{"White":null,"extra":1}',
			'{"White":{"extra":1}}'
		]) {
			Assert.raises(() -> {
				final bad:Color = Json.parse(json);
			}, String);
		}
		#else
		final color:Color = Json.parse(repeated);
		Assert.same(Rgb(4, 2, 3), color);
		#end
	}

	public function testComplexNestedParameterizedEnums() {
		final json = '{"primary": {"Hsv": {"hue": 0.0, "saturation": 100.0, "value": 100.0}}, "palette": [{"Rgb": {"a": 255, "b": 0, "c": 0}}, "White", {"Hsl": {"value": {"hue": 180.0, "saturation": 50.0, "lightness": 50.0}}}]}';
		final parsed:ComplexEnumStruct = Json.parse(json);

		switch parsed.primary {
			case Hsv(data):
				Assert.equals(0.0, data.hue);
				Assert.equals(100.0, data.saturation);
				Assert.equals(100.0, data.value);
			default:
				Assert.fail("Expected primary Hsv");
		}

		Assert.equals(3, parsed.palette.length);

		switch parsed.palette[0] {
			case Rgb(a, b, c):
				Assert.equals(255, a);
				Assert.equals(0, b);
				Assert.equals(0, c);
			default:
				Assert.fail("Expected palette[0] Rgb");
		}

		switch parsed.palette[1] {
			case White:
				Assert.pass();
			default:
				Assert.fail("Expected palette[1] White");
		}

		switch parsed.palette[2] {
			case Hsl(data):
				Assert.equals(180.0, data.hue);
				Assert.equals(50.0, data.saturation);
				Assert.equals(50.0, data.lightness);
			default:
				Assert.fail("Expected palette[2] Hsl");
		}
	}

	public function testRecursiveEnum() {
		final json = '{"JArr": {"items": ["JNull", {"JBool": {"b": true}}, {"JNum": {"n": 42.0}}, {"JStr": {"s": "hello"}}, {"JArr": {"items": ["JNull"]}}, {"JObj": {"fields": {"key": {"JStr": {"s": "val"}}}}}]}}';
		final ast:JsonAst = Json.parse(json);
		switch ast {
			case JArr(items):
				Assert.equals(6, items.length);
				Assert.equals(JNull, items[0]);
				switch items[1] {
					case JBool(b): Assert.isTrue(b);
					default: Assert.fail();
				}
				switch items[2] {
					case JNum(n): Assert.equals(42.0, n);
					default: Assert.fail();
				}
				switch items[3] {
					case JStr(s): Assert.equals("hello", s);
					default: Assert.fail();
				}
				switch items[4] {
					case JArr(nested):
						Assert.equals(1, nested.length);
						Assert.equals(JNull, nested[0]);
					default: Assert.fail();
				}
				switch items[5] {
					case JObj(fields):
						switch fields.get("key") {
							case JStr(s): Assert.equals("val", s);
							default: Assert.fail();
						}
					default: Assert.fail();
				}
			default:
				Assert.fail("Expected JArr");
		}
	}

	public function testRepeatedEnumDeduplication() {
		final json = '{"c1": "Red", "c2": "Green", "c3": "Blue"}';
		final obj:{c1:SimpleColor, c2:SimpleColor, c3:SimpleColor} = Json.parse(json);
		Assert.equals(Red, obj.c1);
		Assert.equals(Green, obj.c2);
		Assert.equals(Blue, obj.c3);
	}
}
