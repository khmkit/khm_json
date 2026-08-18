package tests.json;

import khm.Json;
import tests.types.Types;
import utest.Assert;
import utest.Test;

typedef NestedDef = {
	points:{
		p:IPoint
	}
};

typedef MaybeInt = Null<Int>;
typedef MaybeFloat = Null<Float>;
typedef MaybePoint = Null<{x:Int, y:Int}>;
typedef DeepNullable = MaybeInt;

@:jsonParse((raw:Int) -> raw + 1)
@:jsonStringify((value:Int) -> value - 1)
typedef OffsetInt = Int;

typedef OffsetAlias = OffsetInt;

@:jsonParse((raw:Int) -> raw + 1)
typedef ReadOffset = Int;

@:jsonStringify((value:Int) -> value - 1)
typedef WriteOverRead = ReadOffset;

@:jsonStringify((value:Int) -> value - 1)
typedef WriteOffset = Int;

@:jsonParse((raw:Int) -> raw + 1)
typedef ReadOverWrite = WriteOffset;

enum GameStatus {
	Idle;
	Playing;
	GameOver;
}

abstract FlexiblePoint(IPoint) from IPoint {
	public inline function new(p:IPoint) {
		this = p;
	}

	public var x(get, never):Int;

	inline function get_x()
		return this.x;

	public var y(get, never):Int;

	inline function get_y()
		return this.y;

	@:from public static inline function fromStruct(obj:{x:Int, y:Int}):FlexiblePoint {
		return new FlexiblePoint(new IPoint(obj.x, obj.y));
	}

	@:from public static inline function fromInt(i:Int):FlexiblePoint {
		return new FlexiblePoint(new IPoint(i, i));
	}

	@:from public static inline function fromString(s:String):FlexiblePoint {
		final parts = s.split(",");
		return new FlexiblePoint(new IPoint(Std.parseInt(parts[0]), Std.parseInt(parts[1])));
	}

	@:from public static inline function fromArray(arr:Array<Int>):FlexiblePoint {
		return new FlexiblePoint(new IPoint(arr[0], arr[1]));
	}
}

abstract Point3DOptional(IPoint) from IPoint {
	public inline function new(p:IPoint) {
		this = p;
	}

	public var x(get, never):Int;

	inline function get_x()
		return this.x;

	public var y(get, never):Int;

	inline function get_y()
		return this.y;

	@:from public static inline function fromStruct(obj:{x:Int, y:Int, ?z:Int}):Point3DOptional {
		return new Point3DOptional(new IPoint(obj.x, obj.y));
	}

	@:from public static inline function fromString(s:String):Point3DOptional {
		final parts = s.split(",");
		return
			new Point3DOptional(new IPoint(Std.parseInt(parts[0]), Std.parseInt(parts[1])));
	}
}

abstract StringId(String) from String to String {}
abstract NumberVal(Float) from Float to Float {}
abstract Flag(Bool) from Bool to Bool {}

class TestJsonSimple extends Test {
	function testNestedObjects() {
		final jsonData = '{"points":{"p":{"x": 1, "y": 2}}}';
		final json:{points:{p:IPoint}} = Json.parse(jsonData);
		Assert.isTrue(Std.isOfType(json.points.p, IPointImpl));
		Assert.equals(1, json.points.p.x);
		Assert.equals(2, json.points.p.y);
	}

	function testDirectAbstract() {
		final p:IPoint = Json.parse('{"x": 10, "y": 20}');
		Assert.isTrue(Std.isOfType(p, IPointImpl));
		Assert.equals(10, p.x);
		Assert.equals(20, p.y);
	}

	function testNullable() {
		final nullData = '{"p": null}';
		final nullJson:{p:Null<IPoint>} = Json.parse(nullData);
		Assert.isNull(nullJson.p);

		final notNullJson:{p:Null<IPoint>} = Json.parse('{"p":{"x": 5, "y": 6}}');
		Assert.notNull(notNullJson.p);
		Assert.equals(5, notNullJson.p.x);
		Assert.equals(6, notNullJson.p.y);
	}

	function testArray() {
		final arrJson:Array<IPoint> = Json.parse('[{"x": 1, "y": 2}, {"x": 3, "y": 4}]');
		Assert.equals(2, arrJson.length);
		Assert.equals(1, arrJson[0].x);
		Assert.equals(4, arrJson[1].y);

		final complexArr:Array<{name:String, p:IPoint}> = Json.parse('[{"name":"a","p":{"x":1,"y":2}},{"name":"b","p":{"x":3,"y":4}}]');
		Assert.equals("a", complexArr[0].name);
		Assert.equals(1, complexArr[0].p.x);
		Assert.equals(4, complexArr[1].p.y);
	}

	function testArrayNullSafety() {
		final nullArrJson:{arr:Null<Array<IPoint>>} = Json.parse('{"arr": null}');
		Assert.isNull(nullArrJson.arr);

		final missingArrJson:{arr:Null<Array<IPoint>>} = Json.parse('{}');
		Assert.isNull(missingArrJson.arr);
	}

	function testMultipleFields() {
		final multi:{p1:IPoint, p2:IPoint, count:Int} = Json.parse('{"p1":{"x":1,"y":2},"p2":{"x":3,"y":4},"count":10}');
		Assert.equals(1, multi.p1.x);
		Assert.equals(4, multi.p2.y);
		Assert.equals(10, multi.count);
	}

	function testTypedef() {
		final jsonData = '{"points":{"p":{"x": 1, "y": 2}}}';
		final fromTypedef:NestedDef = Json.parse(jsonData);
		Assert.equals(1, fromTypedef.points.p.x);
		Assert.equals(2, fromTypedef.points.p.y);
	}

	function testMultiFromAbstract() {
		final pStruct:{p:FlexiblePoint} = Json.parse('{"p":{"x": 10, "y": 20}}');
		Assert.equals(10, pStruct.p.x);
		Assert.equals(20, pStruct.p.y);

		final pInt:{p:FlexiblePoint} = Json.parse('{"p": 7}');
		Assert.equals(7, pInt.p.x);
		Assert.equals(7, pInt.p.y);

		final pStr:{p:FlexiblePoint} = Json.parse('{"p": "30,40"}');
		Assert.equals(30, pStr.p.x);
		Assert.equals(40, pStr.p.y);

		final pArr:{p:FlexiblePoint} = Json.parse('{"p": [50, 60]}');
		Assert.equals(50, pArr.p.x);
		Assert.equals(60, pArr.p.y);

		final mixedList:Array<FlexiblePoint> = Json.parse('[{"x": 1, "y": 2}, 3, "4,5", [6, 7]]');
		Assert.equals(4, mixedList.length);
		Assert.equals(1, mixedList[0].x);
		Assert.equals(2, mixedList[0].y);
		Assert.equals(3, mixedList[1].x);
		Assert.equals(3, mixedList[1].y);
		Assert.equals(4, mixedList[2].x);
		Assert.equals(5, mixedList[2].y);
		Assert.equals(6, mixedList[3].x);
		Assert.equals(7, mixedList[3].y);
	}

	function testOptionalFieldsInAbstractFrom() {
		final pOmitZ:{p:Point3DOptional} = Json.parse('{"p":{"x": 10, "y": 20}}');
		Assert.equals(10, pOmitZ.p.x);
		Assert.equals(20, pOmitZ.p.y);

		final pWithZ:{p:Point3DOptional} = Json.parse('{"p":{"x": 10, "y": 20, "z": 30}}');
		Assert.equals(10, pWithZ.p.x);
		Assert.equals(20, pWithZ.p.y);

		final pStr:{p:Point3DOptional} = Json.parse('{"p": "50,60"}');
		Assert.equals(50, pStr.p.x);
		Assert.equals(60, pStr.p.y);
	}

	function testSinglePrimitiveFromAbstract() {
		final sid:StringId = Json.parse('"user_123"');
		Assert.equals("user_123", (sid : String));

		final nval:NumberVal = Json.parse('3.14');
		Assert.equals(3.14, (nval : Float));

		final flag:Flag = Json.parse('true');
		Assert.isTrue((flag : Bool));
	}

	function testMap() {
		final stringMap:Map<String,
			IPoint> = Json.parse('{"hero": {"x": 10, "y": 20}, "enemy": {"x": 30, "y": 40}}');
		Assert.notNull(stringMap);
		Assert.equals(10, stringMap.get("hero").x);
		Assert.equals(40, stringMap.get("enemy").y);

		final intMap:Map<Int,
			IPoint> = Json.parse('{"10": {"x": 1, "y": 2}, "20": {"x": 3, "y": 4}}');
		Assert.notNull(intMap);
		Assert.equals(1, intMap.get(10).x);
		Assert.equals(4, intMap.get(20).y);
	}

	function testEnum() {
		final status:GameStatus = Json.parse('"Playing"');
		Assert.equals(Playing, status);

		final nullStatus:Null<GameStatus> = Json.parse('null');
		Assert.isNull(nullStatus);
	}

	function testNestedArray() {
		final grid:Array<Array<IPoint>> = Json.parse('[[{"x": 1, "y": 2}, {"x": 3, "y": 4}], [{"x": 5, "y": 6}]]');
		Assert.equals(2, grid.length);
		Assert.equals(2, grid[0].length);
		Assert.equals(1, grid[0][0].x);
		Assert.equals(4, grid[0][1].y);
		Assert.equals(5, grid[1][0].x);
	}

	function testTypedefNullable() {
		final mi1:MaybeInt = Json.parse("42");
		Assert.equals(42, mi1);

		final mi2:MaybeInt = Json.parse("null");
		Assert.isNull(mi2);

		final mf1:MaybeFloat = Json.parse("3.14");
		Assert.equals(3.14, mf1);

		final mf2:MaybeFloat = Json.parse("null");
		Assert.isNull(mf2);

		final mp1:MaybePoint = Json.parse('{"x": 10, "y": 20}');
		Assert.notNull(mp1);
		Assert.equals(10, mp1.x);
		Assert.equals(20, mp1.y);

		final mp2:MaybePoint = Json.parse("null");
		Assert.isNull(mp2);

		final deep1:DeepNullable = Json.parse("100");
		Assert.equals(100, deep1);

		final deep2:DeepNullable = Json.parse("null");
		Assert.isNull(deep2);

		final structWithMaybe:{val:MaybeInt, pt:MaybePoint} = Json.parse('{"val": 99, "pt": null}');
		Assert.equals(99, structWithMaybe.val);
		Assert.isNull(structWithMaybe.pt);
	}

	public function testAliasedConversions() {
		final id:OffsetAlias = Json.parse("12");
		Assert.equals(13, id);
		Assert.equals("12", Json.stringify(id));
		final ids:Array<OffsetAlias> = Json.parse("[1,2]");
		Assert.same([2, 3], ids);
		Assert.equals("[1,2]", Json.stringify(ids));
		final maybe:Null<OffsetAlias> = Json.parse("2");
		Assert.equals(3, maybe);
		Assert.equals("2", Json.stringify(maybe));
	}

	public function testSplitAliasHooks() {
		final a:WriteOverRead = Json.parse("10");
		final b:ReadOverWrite = Json.parse("10");
		Assert.equals(11, a);
		Assert.equals(11, b);
		Assert.equals("10", Json.stringify(a));
		Assert.equals("10", Json.stringify(b));
	}

	public function testNullableRoots() {
		final pt:MaybePoint = Json.parse("  null ");
		Assert.isNull(pt);
		Assert.equals("null", Json.stringify(pt));
		final full:MaybePoint = Json.parse('{"x":3,"y":0}');
		Assert.equals('{"x":3,"y":0}', Json.stringify(full));
		Assert.raises(() -> {
			final bad:MaybePoint = Json.parse("null {}");
		}, String);
		Assert.raises(() -> {
			final bad:MaybeInt = Json.parse("null 42");
		}, String);
	}

	public function testNestedNulls() {
		final values:Array<Null<MaybeInt>> = Json.parse("[1,null,-2]");
		Assert.equals("[1,null,-2]", Json.stringify(values));
		final missing:Null<Null<Int>> = Json.parse("null");
		Assert.isNull(missing);
		Assert.equals("null", Json.stringify(missing));
	}
}
