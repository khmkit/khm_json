package tests.json;

import haxe.ds.Either;
import haxe.ds.Option;
import haxe.ds.Vector;
import khm.Json;
import tests.types.Types;
import utest.Assert;
import utest.Test;

typedef VectorRow = {
	@:json("user_id") var id:Int;
	var ?note:String;
}

@:jsonStringify(box -> box.row)
typedef RowEnvelope = {var row:VectorRow;}

abstract RowList<T>(Array<T>) from Array<T> {}

enum Option2 {
	@:json("none") None2;
	Some2(some2:{});
}

enum ArgLess {
	@:json("a") A;
	@:json({name: "b"}) B;
	C(c:Int);
}

enum RenameConstructor {
	@:json("a") A(v:Int);
	@:json("b") B(b:{v:String});
}

enum Item {
	@:json({type: "sword"}) Sword(damage:{max:Int});
	@:json({type: "staff"}) Staff(block:Float, ?magic:Int);
}

enum OmitOptional {
	@:json({type: "staff"}) Staff(block:Float, ?magic:Int);
	@:json({marker: _}) A(?skip:Int, marker:Int, ?tail:String);
}

@:json({v: "1"})
enum PresenceShape {
	@:json({type: "circle"}) Circle(Circle:{radius:Float});
	@:json({type: "rect", w: _}) Rect(Rect:{w:Float, h:Float});
}

@:json({kind: "msg"})
enum PresenceOnly {
	@:json({payload: _}) WithPayload(payload:String, ?extra:Int);
	@:json({empty: true}) Empty;
}

@:json({kind: "msg"})
enum PresenceOnly2 {
	@:json({payload: _}) WithNullablePayload(payload:Null<String>, ?extra:Int);
	@:json({empty: true}) Empty;
}

abstract MyEnumAbstract(String) {
	public static var A = "aaa";
	public static var B = "bbb";
	public static var C = "ccc";
}

abstract IntAbstract(Int) from Int to Int {
	public static var A:IntAbstract = 1;
	public static var B:IntAbstract = 2;
}

private enum abstract VeryPrivate(Int) {
	var A = 0;
	var B = 1;
}

class RocketWriter {
	public function new(v:Dynamic) {}

	public function prepare(r:Rocket) {
		return {alt: r.altitude};
	}
}

@:jsonStringify(tests.json.TestJsonWriter.RocketWriter)
class Rocket {
	public var altitude:Float;

	public function new(altitude:Float) {
		this.altitude = altitude;
	}
}

@:jsonStringify((r) -> {alt: r.altitude})
@:forward
abstract Rocket3(Rocket) from Rocket to Rocket {
	public inline function new(alt:Float)
		this = new Rocket(alt);
}

abstract Box<T>(T) from T {
	@:to public function asRecord():{v:T} {
		return {v: this};
	}
}

abstract Wrapped<T>({value:T}) from {value:T} {
	@:to public function unwrap():T {
		return this.value;
	}
}

abstract Pair<A, B>({a:A, b:B}) {
	public inline function new(a:A, b:B)
		this = {a: a, b: b};

	@:to public inline function toArray():Array<Dynamic>
		return [this.a, this.b];
}

abstract CustomNamedTo(Int) {
	public inline function new(v:Int)
		this = v;

	@:to public inline function serializeRepresentation():{count:Int}
		return {count: this};
}

typedef EscapedKey = {
	@:json('a"b\\c\n') var value:Int;
}

class TestJsonWriter extends Test {
	public function testEscapedFieldName() {
		final data:EscapedKey = {value: 42};
		final json = Json.stringify(data);
		Assert.equals('{"a\\"b\\\\c\\n":42}', json);
		final parsed:EscapedKey = Json.parse(json);
		Assert.equals(42, parsed.value);
	}

	public function testOption() {
		final o1:Option<Int> = None;
		Assert.equals('"None"', Json.stringify(o1));

		final o2:Option<Int> = Some(1);
		Assert.equals('{"Some":{"v":1}}', Json.stringify(o2));

		final o3:Option2 = None2;
		Assert.equals('"none"', Json.stringify(o3));

		final o4:Option2 = Some2({});
		Assert.equals('{"Some2":{}}', Json.stringify(o4));
	}

	public function testEmptyAnon() {
		final data:{} = {};
		Assert.equals('{}', Json.stringify(data));
	}

	public function testBackslashEscape() {
		final data:{key:String} = {key: '\\s'};
		Assert.equals('{"key":"\\\\s"}', Json.stringify(data));

		final data2:{key:String} = {key: 'hello "world"\n\t\r'};
		Assert.equals('{"key":"hello \\"world\\"\\n\\t\\r"}', Json.stringify(data2));
	}

	public function testDynamicAndAny() {
		final dObj:Dynamic = {};
		Assert.equals('{}', Json.stringify(dObj));

		final dStr:Dynamic = 's';
		Assert.equals('"s"', Json.stringify(dStr));

		final dInt:Dynamic = 1;
		Assert.equals('1', Json.stringify(dInt));

		final dFloat:Dynamic = 1.2;
		Assert.equals('1.2', Json.stringify(dFloat));

		final dArr:Dynamic = ['a', 1.2];
		Assert.equals('["a",1.2]', Json.stringify(dArr));

		final aInt:Any = 42;
		Assert.equals('42', Json.stringify(aInt));

		final aStr:Any = "any string";
		Assert.equals('"any string"', Json.stringify(aStr));
	}

	public function testNativeFieldRename() {
		final o:{@:json("default") var _default:Int;} = {_default: 1};
		Assert.equals('{"default":1}', Json.stringify(o));
	}

	public function testVector() {
		final v = new Vector(3);
		for (i in 0...v.length) v[i] = i;
		Assert.equals('[0,1,2]', Json.stringify(v));

		final vObj = new Vector(2);
		vObj[0] = {name: "x", val: 1};
		vObj[1] = {name: "y", val: 2};
		Assert.equals('[{"name":"x","val":1},{"name":"y","val":2}]', Json.stringify(vObj));
	}

	public function testTypedCollections() {
		final rows:Array<VectorRow> = [{id: 1, note: null}];
		final list:RowList<VectorRow> = rows;
		final vector = Vector.fromArrayCopy(rows);
		final json = Json.stringify(vector);
		Assert.equals('[{"user_id":1}]', json);
		Assert.equals(json, Json.stringify(list));
		final parsed:RowList<VectorRow> = Json.parse(json);
		Assert.equals(json, Json.stringify(parsed));
		final decoded:Vector<VectorRow> = Json.parse(json);
		Assert.equals(1, decoded[0].id);
		final colors = Vector.fromArrayCopy([ArgLess.A, ArgLess.C(2)]);
		final encoded = Json.stringify(colors);
		Assert.equals('["a",{"C":{"c":2}}]', encoded);
		final values:Vector<ArgLess> = Json.parse(encoded);
		Assert.same(colors[1], values[1]);
	}

	public function testEnumAbstract() {
		Assert.equals('"aaa"', Json.stringify(MyEnumAbstract.A));
		Assert.equals('1', Json.stringify(IntAbstract.A));
		Assert.equals('{"a":1}', Json.stringify({a: IntAbstract.A}));
		Assert.equals('0', Json.stringify(VeryPrivate.A));
		Assert.equals('{"foo":1}', Json.stringify({foo: VeryPrivate.B}));
	}

	public function testOptionalFields() {
		var o:{
			?xxxxx:Int,
			yyyyy:Int,
			?zzzzz:Int,
		} = {yyyyy: 5};
		Assert.equals('{"yyyyy":5}', Json.stringify(o));

		o.zzzzz = 4;
		Assert.equals('{"yyyyy":5,"zzzzz":4}', Json.stringify(o));

		var o2:{
			?xxxxx:Int,
			?yyyyy:Int,
			?zzzzz:Int,
		} = {};
		Assert.equals('{}', Json.stringify(o2));

		o2.yyyyy = 5;
		Assert.equals('{"yyyyy":5}', Json.stringify(o2));
	}

	public function testOptionalFieldsAroundRequiredKey() {
		final data:{
			?active:Bool,
			alias:Option<String>,
			id:Int,
			?score:Int,
			?ship:Rocket
		} = {alias: None, id: 1};
		Assert.equals('{"id":1}', Json.stringify(data));

		data.alias = Some(null);
		data.score = 0;
		Assert.equals('{"alias":null,"id":1,"score":0}', Json.stringify(data));

		data.active = false;
		data.alias = Some('a"b');
		data.score = null;
		data.ship = new Rocket(5);
		Assert.equals('{"active":false,"alias":"a\\"b","id":1,"ship":{"alt":5}}', Json.stringify(data));
	}

	public function testNestedFieldsWithSameName() {
		final data = {a: {item: {id: 1}}, b: {item: {name: "x"}}, c: {item: {id: 2}}};
		Assert.equals('{"a":{"item":{"id":1}},"b":{"item":{"name":"x"}},"c":{"item":{"id":2}}}', Json.stringify(data));
	}

	public function testCustomStringify() {
		final r = new Rocket(100);
		Assert.equals('{"alt":100}', Json.stringify(r));

		final r3 = new Rocket3(100);
		Assert.equals('{"alt":100}', Json.stringify(r3));
	}

	public function testStringifyHookResult() {
		final box:RowEnvelope = {row: {id: 42}};
		Assert.equals('{"user_id":42}', Json.stringify(box));
	}

	public function testGenericTo() {
		final row:VectorRow = {id: 42};
		final box:Box<VectorRow> = row;
		Assert.equals('{"v":{"user_id":42}}', Json.stringify(box));
		final wrapped:Wrapped<VectorRow> = {value: row};
		Assert.equals('{"user_id":42}', Json.stringify(wrapped));
	}

	public function testPair() {
		final p:Pair<Int, String> = new Pair(1, 'foo');
		Assert.equals('[1,"foo"]', Json.stringify(p));
	}

	public function testEither() {
		final e1:Either<String, Int> = Left('aa');
		Assert.equals('"aa"', Json.stringify(e1));

		final e2:Either<String, Int> = Right(123);
		Assert.equals('123', Json.stringify(e2));

		final e3:Either<String, {id:String}> = Left('aa');
		Assert.equals('"aa"', Json.stringify(e3));

		final e4:Either<String, {id:String}> = Right({id: 'aa'});
		Assert.equals('{"id":"aa"}', Json.stringify(e4));
	}

	public function testOptionInAnon() {
		var e1:{o:Option<String>} = {o: null};
		Assert.equals('{}', Json.stringify(e1));

		var e2:{o:Option<String>} = {o: None};
		Assert.equals('{}', Json.stringify(e2));

		var e3:{o:Option<String>} = {o: Some(null)};
		Assert.equals('{"o":null}', Json.stringify(e3));

		var e4:{o:Option<String>} = {o: Some('s')};
		Assert.equals('{"o":"s"}', Json.stringify(e4));

		var e5:{?o:Option<String>} = {};
		Assert.equals('{}', Json.stringify(e5));

		var e6:{a:Int, o:Option<String>} = {a: 1, o: null};
		Assert.equals('{"a":1}', Json.stringify(e6));

		var e7:{a:Int, o:Option<String>} = {a: 1, o: None};
		Assert.equals('{"a":1}', Json.stringify(e7));

		var e8:{a:Int, o:Option<String>} = {a: 1, o: Some(null)};
		Assert.equals('{"a":1,"o":null}', Json.stringify(e8));

		var e9:{a:Int, o:Option<String>} = {a: 1, o: Some('s')};
		Assert.equals('{"a":1,"o":"s"}', Json.stringify(e9));
	}

	public function testDate() {
		final d:Date = Date.fromTime(0);
		Assert.equals('0', Json.stringify(d));

		final nd:Null<Date> = null;
		Assert.equals('null', Json.stringify(nd));
	}

	public function testArgLessEnum() {
		final a:ArgLess = A;
		Assert.equals('"a"', Json.stringify(a));

		final b:ArgLess = B;
		Assert.equals('{"name":"b"}', Json.stringify(b));

		final c:ArgLess = C(1);
		Assert.equals('{"C":{"c":1}}', Json.stringify(c));
	}

	public function testRenameConstructor() {
		final a:RenameConstructor = A(1);
		Assert.equals('{"a":{"v":1}}', Json.stringify(a));

		final b:RenameConstructor = B({v: 'b'});
		Assert.equals('{"b":{"v":"b"}}', Json.stringify(b));
	}

	public function testOmitOptionalEnumFields() {
		final s:Item = Staff(0.5);
		Assert.equals('{"type":"staff","block":0.5}', Json.stringify(s));

		final a1:OmitOptional = A(null, 1);
		Assert.equals('{"marker":1}', Json.stringify(a1));
		final a1Parsed:OmitOptional = Json.parse(Json.stringify(a1));
		switch a1Parsed {
			case A(skip, marker, tail):
				Assert.isNull(skip);
				Assert.equals(1, marker);
				Assert.isNull(tail);
			default:
				Assert.fail("Expected A");
		}

		final a2:OmitOptional = A(2, 1);
		Assert.equals('{"skip":2,"marker":1}', Json.stringify(a2));
		final a2Parsed:OmitOptional = Json.parse(Json.stringify(a2));
		switch a2Parsed {
			case A(skip, marker, tail):
				Assert.equals(2, skip);
				Assert.equals(1, marker);
				Assert.isNull(tail);
			default:
				Assert.fail("Expected A");
		}

		final a3:OmitOptional = A(null, 1, 'x');
		Assert.equals('{"marker":1,"tail":"x"}', Json.stringify(a3));
		final a3Parsed:OmitOptional = Json.parse(Json.stringify(a3));
		switch a3Parsed {
			case A(skip, marker, tail):
				Assert.isNull(skip);
				Assert.equals(1, marker);
				Assert.equals('x', tail);
			default:
				Assert.fail("Expected A");
		}
	}

	public function testLazyField() {
		final l:{foo:() -> Int} = {foo: () -> 42};
		Assert.equals('{"foo":42}', Json.stringify(l));
	}

	public function testPresenceAndInline() {
		final c:PresenceShape = Circle({radius: 1.5});
		Assert.equals('{"v":"1","type":"circle","radius":1.5}', Json.stringify(c));

		final r:PresenceShape = Rect({w: 2.0, h: 3.0});
		Assert.equals('{"v":"1","type":"rect","h":3,"w":2}', Json.stringify(r));

		final rParsed:PresenceShape = Json.parse(Json.stringify(r));
		switch rParsed {
			case Rect(box):
				Assert.equals(2.0, box.w);
				Assert.equals(3.0, box.h);
			default:
				Assert.fail("Expected Rect");
		}

		final p1:PresenceOnly = WithPayload("p");
		Assert.equals('{"kind":"msg","payload":"p"}', Json.stringify(p1));

		final p2:PresenceOnly = Empty;
		Assert.equals('{"kind":"msg","empty":true}', Json.stringify(p2));

		final p1_2:PresenceOnly2 = WithNullablePayload(null);
		Assert.equals('{"kind":"msg","payload":null}', Json.stringify(p1_2));

		final p1Parsed:PresenceOnly = Json.parse(Json.stringify(p1));
		switch p1Parsed {
			case WithPayload(payload, _):
				Assert.equals("p", payload);
			default:
				Assert.fail("Expected WithPayload");
		}

		final p1_2Parsed:PresenceOnly2 = Json.parse(Json.stringify(p1_2));
		switch p1_2Parsed {
			case WithNullablePayload(payload, _):
				Assert.isNull(payload);
			default:
				Assert.fail("Expected WithNullablePayload");
		}
	}

	public function testCustomNamedTo() {
		final obj:CustomNamedTo = new CustomNamedTo(42);
		Assert.equals('{"count":42}', Json.stringify(obj));
	}

	public function testDeclarationOrder() {
		final obj:{z:Int, a:Int, m:Int} = {z: 1, a: 2, m: 3};
		Assert.equals('{"a":2,"m":3,"z":1}', Json.stringify(obj));

		final obj2:{?b:Int, a:Int} = {b: 1, a: 2};
		Assert.equals('{"a":2,"b":1}', Json.stringify(obj2));
	}

	public function testMapStringify() {
		final sm:Map<String, Int> = ["alpha" => 1, "beta" => 2];
		final smStr = Json.stringify(sm);
		Assert.isTrue(smStr.indexOf('"alpha":1') >= 0);
		Assert.isTrue(smStr.indexOf('"beta":2') >= 0);

		final im:Map<Int, String> = [10 => "ten", 20 => "twenty"];
		final imStr = Json.stringify(im);
		Assert.isTrue(imStr.indexOf('"10":"ten"') >= 0);
		Assert.isTrue(imStr.indexOf('"20":"twenty"') >= 0);

		final stringMap = new haxe.ds.StringMap<Int>();
		stringMap.set("k", 100);
		Assert.equals('{"k":100}', Json.stringify(stringMap));

		final intMap = new haxe.ds.IntMap<String>();
		intMap.set(5, "five");
		Assert.equals('{"5":"five"}', Json.stringify(intMap));

		final complexMap:Map<String, {id:Int}> = ["item" => {id: 42}];
		Assert.equals('{"item":{"id":42}}', Json.stringify(complexMap));
	}
}
