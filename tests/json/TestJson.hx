package tests.json;

import haxe.ds.IntMap;
import haxe.ds.StringMap;
import khm.Json;
import tests.types.Types;
import utest.Assert;
import utest.Test;

typedef SimpleUser = {
	name:String,
	age:Int,
	active:Bool,
	?tag:String
};

enum ActionType {
	@:json("act_jump") Jump;
	@:json("act_run") Run;
	@:json("act_attack") Attack;
	Idle;
}

@:forward
abstract CustomSpeed(Float) from Float to Float {
	public inline function new(v:Float)
		this = v;

	@:from public static inline function fromStruct(obj:{speed:Float}):CustomSpeed {
		return new CustomSpeed(obj.speed);
	}

	@:from public static inline function fromInt(i:Int):CustomSpeed {
		return new CustomSpeed(i);
	}
}

@:forward
@:jsonParse((raw:{rawVal:Int}) -> (cast raw.rawVal * 10:tests.json.TestJson.CustomWrap))
abstract CustomWrap(Int) from Int to Int {
	public inline function new(v:Int)
		this = v;
}

class TestJson extends Test {
	public function testPrimitives() {
		final i:Int = Json.parse("42");
		Assert.equals(42, i);

		final negI:Int = Json.parse("-123");
		Assert.equals(-123, negI);

		final f:Float = Json.parse("3.14159");
		Assert.isTrue(Math.abs(f - 3.14159) < 0.0001);

		final bTrue:Bool = Json.parse("true");
		Assert.isTrue(bTrue);

		final bFalse:Bool = Json.parse("false");
		Assert.isFalse(bFalse);

		final s:String = Json.parse("\"Hello \\\"world\\\"!\\nTab:\\tDone.\"");
		Assert.equals("Hello \"world\"!\nTab:\tDone.", s);
	}

	public function testNullSafety() {
		final nInt:Null<Int> = Json.parse("null");
		Assert.isNull(nInt);

		final notNullInt:Null<Int> = Json.parse("99");
		Assert.equals(99, notNullInt);

		final nStr:Null<String> = Json.parse("null");
		Assert.isNull(nStr);

		final nUser:Null<SimpleUser> = Json.parse("null");
		Assert.isNull(nUser);
	}

	public function testAnonymousStructures() {
		final user:SimpleUser = Json.parse('{"name": "Alice", "age": 30, "active": true, "tag": "admin"}');
		Assert.equals("Alice", user.name);
		Assert.equals(30, user.age);
		Assert.isTrue(user.active);
		Assert.equals("admin", user.tag);

		// Optional field omitted
		final user2:SimpleUser = Json.parse('{"name": "Bob", "age": 25, "active": false}');
		Assert.equals("Bob", user2.name);
		Assert.equals(25, user2.age);
		Assert.isFalse(user2.active);
		Assert.isNull(user2.tag);

		#if !khm_json_strict
		// Extra unknown fields ignored
		final user3:SimpleUser = Json.parse('{"name": "Charlie", "extra": 12345, "age": 40, "active": true, "nested": {"x": 1}}');
		Assert.equals("Charlie", user3.name);
		Assert.equals(40, user3.age);
		#end

		// Missing required field throws error
		var threw = false;
		try {
			final userFail:SimpleUser = Json.parse('{"name": "Incomplete"}');
		} catch (e:Dynamic) {
			threw = true;
		}
		Assert.isTrue(threw);
	}

	public function testArrays() {
		final ints:Array<Int> = Json.parse("[1, 2, 3, 4, 5]");
		Assert.equals(5, ints.length);
		Assert.equals(1, ints[0]);
		Assert.equals(5, ints[4]);

		final empty:Array<String> = Json.parse("[]");
		Assert.equals(0, empty.length);

		final nullArr:Null<Array<Int>> = Json.parse("null");
		Assert.isNull(nullArr);

		final matrix:Array<Array<Int>> = Json.parse("[[1, 2], [3, 4, 5], []]");
		Assert.equals(3, matrix.length);
		Assert.equals(2, matrix[0].length);
		Assert.equals(3, matrix[1].length);
		Assert.equals(0, matrix[2].length);
	}

	public function testMaps() {
		final sm:StringMap<Int> = Json.parse('{"apple": 5, "banana": 10, "cherry": 15}');
		Assert.equals(5, sm.get("apple"));
		Assert.equals(10, sm.get("banana"));
		Assert.equals(15, sm.get("cherry"));

		final im:IntMap<String> = Json.parse('{"1": "first", "20": "second"}');
		Assert.equals("first", im.get(1));
		Assert.equals("second", im.get(20));
	}

	public function testEnums() {
		final jump:ActionType = Json.parse("\"act_jump\"");
		Assert.equals(ActionType.Jump, jump);

		final attack:ActionType = Json.parse("\"act_attack\"");
		Assert.equals(ActionType.Attack, attack);

		final idle:ActionType = Json.parse("\"Idle\"");
		Assert.equals(ActionType.Idle, idle);
	}

	public function testAbstractsWithFrom() {
		// IPoint from struct
		final p1:IPoint = Json.parse('{"x": 10, "y": 20}');
		Assert.equals(10, p1.x);
		Assert.equals(20, p1.y);

		// Point from struct
		final fp1:Point = Json.parse('{"x": 1.5, "y": 2.5}');
		Assert.equals(1.5, fp1.x);
		Assert.equals(2.5, fp1.y);

		// Point from float
		final fp2:Point = Json.parse('7.25');
		Assert.equals(7.25, fp2.x);
		Assert.equals(7.25, fp2.y);

		// Rect from struct
		final r:Rect = Json.parse('{"x": 0.0, "y": 10.0, "w": 100.0, "h": 200.0}');
		Assert.equals(0.0, r.x);
		Assert.equals(10.0, r.y);
		Assert.equals(100.0, r.w);
		Assert.equals(200.0, r.h);

		// Custom multi @:from speed (number vs struct)
		final sNum:CustomSpeed = Json.parse("120.5");
		Assert.equals(120.5, (sNum : Float));

		final sStruct:CustomSpeed = Json.parse('{"speed": 85.0}');
		Assert.equals(85.0, (sStruct : Float));
	}

	public function testCustomJsonParseCallback() {
		final wrap:CustomWrap = Json.parse('{"rawVal": 7}');
		Assert.equals(70, (wrap : Int));
	}

	public function testComplexVerletJson() {
		final jsonStr = '{
			"staticBodies": [
				{
					"dots": [
						{"pos": {"x": 10.0, "y": 20.0}, "prevPos": {"x": 10.0, "y": 20.0}, "fixed": true, "gravity": {"x": 0.0, "y": 9.8}}
					],
					"constraints": [],
					"joints": [],
					"fixed": false,
					"layers": 1,
					"ignoreLayers": 0,
					"state": null
				}
			],
			"playerPos": {"x": 100.0, "y": 200.0},
			"iterations": 5,
			"gravity": {"x": 0.0, "y": 9.81},
			"bounds": {"x": 0.0, "y": 0.0, "w": 1920.0, "h": 1080.0}
		}';

		final map:MapJson = Json.parse(jsonStr);
		Assert.equals(1, map.staticBodies.length);
		Assert.equals(100.0, map.playerPos.x);
		Assert.equals(200.0, map.playerPos.y);
		Assert.equals(5, map.iterations);
		Assert.equals(9.81, map.gravity.y);
		Assert.equals(1920.0, map.bounds.w);
		Assert.equals(1, map.staticBodies[0].dots.length);
		Assert.isTrue(map.staticBodies[0].dots[0].fixed);
	}
}
