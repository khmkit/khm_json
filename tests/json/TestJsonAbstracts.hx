package tests.json;

import khm.Json;
import tests.types.Types;
import utest.Assert;
import utest.Test;

using StringTools;

abstract SingleFromAbstract(Int) from Int to Int {
	public inline function new(v:Int) {
		this = v;
	}

	@:from public static inline function fromString(s:String):SingleFromAbstract {
		return new SingleFromAbstract(Std.parseInt(s));
	}
}

abstract MultiFromType(String) {
	public inline function new(v:String) {
		this = v;
	}

	public var value(get, never):String;

	inline function get_value():String
		return this;

	@:from public static inline function fromString(s:String):MultiFromType {
		return new MultiFromType("str:" + s);
	}

	@:from public static inline function fromInt(i:Int):MultiFromType {
		return new MultiFromType("int:" + i);
	}

	@:from public static inline function fromFloat(f:Float):MultiFromType {
		return new MultiFromType("float:" + f);
	}

	@:from public static inline function fromBool(b:Bool):MultiFromType {
		return new MultiFromType("bool:" + b);
	}

	@:from public static inline function fromStruct(obj:{tag:String}):MultiFromType {
		return new MultiFromType("struct:" + obj.tag);
	}

	@:from public static inline function fromArray(arr:Array<Int>):MultiFromType {
		return new MultiFromType("arr:" + arr.join(","));
	}
}

enum Payload {
	Empty;
	Put(id:Int);
}

abstract MultiPayload(Dynamic) from Payload from Int to Dynamic {}
abstract OpenPayload(Dynamic) from Payload from Dynamic to Dynamic {}

class CustomDateParser {
	public function new() {}

	public function parse(raw:{timestamp:Float}):CustomDateClass {
		return new CustomDateClass(raw.timestamp + 1000.0);
	}
}

@:jsonParse(tests.json.TestJsonAbstracts.CustomDateParser)
class CustomDateClass {
	public var time:Float;

	public function new(time:Float) {
		this.time = time;
	}
}

class StaticDateParser {
	public static function parse(raw:String):StaticParsedClass {
		return new StaticParsedClass(Std.parseInt(raw) * 10);
	}
}

@:jsonParse(tests.json.TestJsonAbstracts.StaticDateParser)
class StaticParsedClass {
	public var value:Int;

	public function new(value:Int) {
		this.value = value;
	}
}

@:jsonParse((raw:{alt:Float}) ->
	new tests.json.TestJsonAbstracts.RocketCustom(raw.alt * 2.0))
class RocketCustom {
	public var altitude:Float;

	public function new(altitude:Float) {
		this.altitude = altitude;
	}
}

abstract DynamicSingle(Dynamic) {
	public inline function new(v:Dynamic) {
		this = v;
	}

	public var raw(get, never):Dynamic;

	inline function get_raw():Dynamic
		return this;

	@:from public static inline function fromDynamic(d:Dynamic):DynamicSingle {
		return new DynamicSingle(d);
	}
}

abstract DynamicMulti(Dynamic) {
	public inline function new(v:Dynamic) {
		this = v;
	}

	public var raw(get, never):Dynamic;

	inline function get_raw():Dynamic
		return this;

	@:from public static inline function fromString(s:String):DynamicMulti {
		return new DynamicMulti("str:" + s);
	}

	@:from public static inline function fromDynamic(d:Dynamic):DynamicMulti {
		return new DynamicMulti(d);
	}
}

typedef RecursiveTreeNode = {
	value:Int,
	?children:Array<RecursiveTree>
}

abstract RecursiveTree(RecursiveTreeNode) from RecursiveTreeNode {
	public inline function new(node:RecursiveTreeNode) {
		this = node;
	}

	public var value(get, never):Int;

	inline function get_value():Int
		return this.value;

	public var children(get, never):Null<Array<RecursiveTree>>;

	inline function get_children():Null<Array<RecursiveTree>>
		return this.children;

	@:from public static inline function fromNode(node:RecursiveTreeNode):RecursiveTree {
		return new RecursiveTree(node);
	}
}

class TestJsonAbstracts extends Test {
	public function testSingleFrom() {
		final a:SingleFromAbstract = Json.parse('"123"');
		Assert.equals(123, (a : Int));
	}

	public function testMultiFromDispatch() {
		final mStr:MultiFromType = Json.parse('"hello"');
		Assert.equals("str:hello", mStr.value);

		final mInt:MultiFromType = Json.parse("42");
		Assert.equals("int:42", mInt.value);

		final mFloat:MultiFromType = Json.parse("3.14");
		Assert.isTrue(mFloat.value.startsWith("float:3.14"));

		final mBool:MultiFromType = Json.parse("true");
		Assert.equals("bool:true", mBool.value);

		final mStruct:MultiFromType = Json.parse('{"tag":"custom"}');
		Assert.equals("struct:custom", mStruct.value);

		final mArr:MultiFromType = Json.parse("[1,2,3]");
		Assert.equals("arr:1,2,3", mArr.value);
	}

	public function testEnumFromDispatch() {
		final put:MultiPayload = Json.parse('{"Put":{"id":7}}');
		Assert.same(Payload.Put(7), (put : Dynamic));
		final empty:MultiPayload = Json.parse('"Empty"');
		Assert.same(Payload.Empty, (empty : Dynamic));
		final value:MultiPayload = Json.parse('42');
		Assert.equals(42, (value : Dynamic));

		final fallback:OpenPayload = Json.parse('{"other":23}');
		Assert.same({other: 23}, (fallback : Dynamic));
		final object:OpenPayload = Json.parse('{"Put":{"id":7}}');
		Assert.same({Put: {id: 7}}, (object : Dynamic));
	}

	public function testPointAndRectAbstracts() {
		final pStruct:Point = Json.parse('{"x": 10.5, "y": 20.5}');
		Assert.isTrue(Math.abs(pStruct.x - 10.5) < 0.001);
		Assert.isTrue(Math.abs(pStruct.y - 20.5) < 0.001);

		final pScalar:Point = Json.parse("50");
		Assert.equals(50.0, pScalar.x);
		Assert.equals(50.0, pScalar.y);

		final rect:Rect = Json.parse('{"x": 0, "y": 0, "w": 1920, "h": 1080}');
		Assert.equals(0.0, rect.x);
		Assert.equals(1920.0, rect.w);
		Assert.equals(1080.0, rect.h);
	}

	public function testCustomJsonParseCallback() {
		final r:RocketCustom = Json.parse('{"alt": 50.0}');
		Assert.equals(100.0, r.altitude);

		final d:CustomDateClass = Json.parse('{"timestamp": 5000.0}');
		Assert.equals(6000.0, d.time);

		final s:StaticParsedClass = Json.parse('"7"');
		Assert.equals(70, s.value);
	}

	public function testDynamicSingleFrom() {
		final dInt:DynamicSingle = Json.parse("123");
		Assert.equals(123, dInt.raw);

		final dStr:DynamicSingle = Json.parse('"test"');
		Assert.equals("test", dStr.raw);

		final dBool:DynamicSingle = Json.parse("true");
		Assert.equals(true, dBool.raw);

		final dObj:DynamicSingle = Json.parse('{"a": 1}');
		Assert.equals(1, dObj.raw.a);

		final dArr:DynamicSingle = Json.parse("[1, 2, 3]");
		Assert.equals(3, (dArr.raw : Array<Dynamic>).length);
	}

	public function testDynamicMultiFrom() {
		final dStr:DynamicMulti = Json.parse('"hello"');
		Assert.equals("str:hello", dStr.raw);

		final dInt:DynamicMulti = Json.parse("42");
		Assert.equals(42, dInt.raw);

		final dObj:DynamicMulti = Json.parse('{"tag": "custom"}');
		Assert.equals("custom", dObj.raw.tag);
	}

	public function testRecursiveAbstract() {
		final json = '{"value": 1, "children": [{"value": 2}, {"value": 3, "children": [{"value": 4}]}]}';
		final tree:RecursiveTree = Json.parse(json);
		Assert.equals(1, tree.value);
		Assert.notNull(tree.children);
		Assert.equals(2, tree.children.length);
		Assert.equals(2, tree.children[0].value);
		Assert.isNull(tree.children[0].children);
		Assert.equals(3, tree.children[1].value);
		Assert.notNull(tree.children[1].children);
		Assert.equals(1, tree.children[1].children.length);
		Assert.equals(4, tree.children[1].children[0].value);
	}
}
