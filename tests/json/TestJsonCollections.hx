package tests.json;

import haxe.DynamicAccess;
import haxe.ds.IntMap;
import haxe.ds.StringMap;
import haxe.ds.Vector;
import khm.Json;
import utest.Assert;
import utest.Test;

typedef ItemData = {
	id:Int,
	tag:String
}

typedef ArrayNode = {
	id:Int,
	children:Array<ArrayNode>
}

class TestJsonCollections extends Test {
	public function testPrimitiveArrays() {
		final arrInt:Array<Int> = Json.parse("[10, 20, 30, 40]");
		Assert.equals(4, arrInt.length);
		Assert.equals(10, arrInt[0]);
		Assert.equals(40, arrInt[3]);

		final arrFloat:Array<Float> = Json.parse("[1.1, 2.2, 3.3]");
		Assert.equals(3, arrFloat.length);
		Assert.isTrue(Math.abs(arrFloat[1] - 2.2) < 0.001);

		final arrStr:Array<String> = Json.parse('["alpha", "beta", "gamma"]');
		Assert.equals(3, arrStr.length);
		Assert.equals("beta", arrStr[1]);

		final emptyArr:Array<Int> = Json.parse("[]");
		Assert.equals(0, emptyArr.length);
	}

	public function testNullableElements() {
		final flags:Array<Null<Bool>> = Json.parse("[null,false,true]");
		Assert.isNull(flags[0]);
		Assert.equals("[null,false,true]", Json.stringify(flags));

		final ids:Array<Null<Int>> = Json.parse("[null,1,null]");
		Assert.equals("[null,1,null]", Json.stringify(ids));

		final values:Vector<Null<Float>> = Json.parse("[1.5,null]");
		Assert.isNull(values[1]);
		Assert.equals("[1.5,null]", Json.stringify(values));

		final groups:StringMap<Array<Null<Int>>> = Json.parse('{"ids":[null,0]}');
		Assert.equals('{"ids":[null,0]}', Json.stringify(groups));

		final scores:StringMap<Null<Int>> = Json.parse('{"score":null}');
		Assert.isTrue(scores.exists("score"));
		Assert.equals('{"score":null}', Json.stringify(scores));

		final active:IntMap<Null<Bool>> = Json.parse('{"1":null}');
		Assert.isTrue(active.exists(1));
		Assert.equals('{"1":null}', Json.stringify(active));
	}

	public function testStructureArrays() {
		final json = '[{"id":1,"tag":"sword"},{"id":2,"tag":"shield"}]';
		final items:Array<ItemData> = Json.parse(json);
		Assert.equals(2, items.length);
		Assert.equals(1, items[0].id);
		Assert.equals("sword", items[0].tag);
		Assert.equals(2, items[1].id);
		Assert.equals("shield", items[1].tag);
	}

	public function testSharedArrayLoops() {
		final json = '{"left":[{"id":1,"children":[{"id":2,"children":[]}]}],"right":[{"id":3,"children":[]},{"id":4,"children":[]}]}';
		final groups:{left:Array<ArrayNode>, right:Array<ArrayNode>} = Json.parse(json);
		Assert.equals(2, groups.left[0].children[0].id);
		Assert.equals(4, groups.right[1].id);
		final encoded = Json.stringify(groups);
		final copy:{left:Array<ArrayNode>, right:Array<ArrayNode>} = Json.parse(encoded);
		Assert.same(groups, copy);
	}

	public function testVectors() {
		final vInt:Vector<Int> = Json.parse("[0, 1, 2, 3]");
		Assert.equals(4, vInt.length);
		for (i in 0...vInt.length) {
			Assert.equals(i, vInt[i]);
		}

		final vFloat:Vector<Float> = Json.parse("[0.5, 1.5, 2.5]");
		Assert.equals(3, vFloat.length);
		Assert.equals(0.5, vFloat[0]);
		Assert.equals(2.5, vFloat[2]);

		final vObj:Vector<{name:String, score:Int}> = Json.parse('[{"name":"alice","score":10},{"name":"bob","score":20}]');
		Assert.equals(2, vObj.length);
		Assert.equals("alice", vObj[0].name);
		Assert.equals(10, vObj[0].score);
		Assert.equals("bob", vObj[1].name);
		Assert.equals(20, vObj[1].score);
	}

	public function testStringMaps() {
		final json = '{"key1": 100, "key2": 200, "key3": 300}';
		final map:Map<String, Int> = Json.parse(json);
		Assert.equals(100, map.get("key1"));
		Assert.equals(200, map.get("key2"));
		Assert.equals(300, map.get("key3"));

		final sMap:StringMap<String> = Json.parse('{"a":"apple","b":"banana"}');
		Assert.equals("apple", sMap.get("a"));
		Assert.equals("banana", sMap.get("b"));

		final complexMap:Map<String,
			{id:Int, title:String}> = Json.parse('{"first":{"id":1,"title":"Doc"},"second":{"id":2,"title":"PDF"}}');
		Assert.equals(1, complexMap.get("first").id);
		Assert.equals("Doc", complexMap.get("first").title);
		Assert.equals(2, complexMap.get("second").id);
		Assert.equals("PDF", complexMap.get("second").title);
	}

	public function testIntMaps() {
		final json = '{"1": "first", "2": "second", "100": "hundred"}';
		final map:Map<Int, String> = Json.parse(json);
		Assert.equals("first", map.get(1));
		Assert.equals("second", map.get(2));
		Assert.equals("hundred", map.get(100));

		final iMap:IntMap<Float> = Json.parse('{"5": 5.5, "10": 10.5}');
		Assert.equals(5.5, iMap.get(5));
		Assert.equals(10.5, iMap.get(10));

		final complexIntMap:Map<Int, Array<String>> = Json.parse('{"1":["a","b"],"2":["c"]}');
		Assert.equals(2, complexIntMap.get(1).length);
		Assert.equals("a", complexIntMap.get(1)[0]);
		Assert.equals("b", complexIntMap.get(1)[1]);
		Assert.equals(1, complexIntMap.get(2).length);
		Assert.equals("c", complexIntMap.get(2)[0]);
	}

	public function testIntMapKeys() {
		final bounds:IntMap<Int> = Json.parse('{"-2147483648":1,"0":2,"2147483647":3}');
		Assert.equals(1, bounds.get(-2147483648));
		Assert.equals(2, bounds.get(0));
		Assert.equals(3, bounds.get(2147483647));
		final roundTrip:IntMap<Int> = Json.parse(Json.stringify(bounds));
		Assert.equals(1, roundTrip.get(-2147483648));
		Assert.equals(2, roundTrip.get(0));
		Assert.equals(3, roundTrip.get(2147483647));

		final escaped:IntMap<Array<Int>> = Json.parse('{"-\\u0031": [42]}');
		Assert.equals(42, escaped.get(-1)[0]);
		Assert.equals('{"-1":[42]}', Json.stringify(escaped));

		for (key in ["", "-", "+12", "012", "-0", "12px", "12.5", "1e3", "0xff", "2147483648", "-2147483649"]) {
			Assert.raises(() -> {
				final map:IntMap<Int> = Json.parse('{"12":1,"$key":2}');
			}, String);
		}
		Assert.raises(() -> {
			final map:IntMap<Array<Int>> = Json.parse('{"12px":[]}');
		}, String);
	}

	public function testDuplicateKeys() {
		final repeated = '{"x":1,"\\u0078":2}';
		#if khm_json_strict
		Assert.raises(() -> {
			final map:Map<String, Int> = Json.parse(repeated);
		}, String);
		Assert.raises(() -> {
			final map:StringMap<Null<Int>> = Json.parse('{"a":null,"a":1}');
		}, String);
		Assert.raises(() -> {
			final map:IntMap<String> = Json.parse('{"1":"a","\\u0031":"b"}');
		}, String);
		Assert.raises(() -> {
			final map:Map<Int, Array<Int>> = Json.parse('{"-1":[],"-1":[1]}');
		}, String);
		Assert.raises(() -> {
			final map:DynamicAccess<Int> = Json.parse(repeated);
		}, String);
		final named:DynamicAccess<Int> = Json.parse('{"__proto__":1,"constructor":2}');
		Assert.equals(1, named.get("__proto__"));
		Assert.raises(() -> {
			final map:DynamicAccess<Int> = Json.parse('{"__proto__":1,"__proto__":2}');
		}, String);
		#else
		final map:Map<String, Int> = Json.parse(repeated);
		Assert.equals(2, map.get("x"));
		final access:DynamicAccess<Int> = Json.parse(repeated);
		Assert.equals(2, access.get("x"));
		#end
	}

	public function testNestedCollections() {
		final json = '{"groupA": [1, 2, 3], "groupB": [4, 5]}';
		final mapOfArrays:Map<String, Array<Int>> = Json.parse(json);
		Assert.equals(3, mapOfArrays.get("groupA").length);
		Assert.equals(2, mapOfArrays.get("groupB").length);
		Assert.equals(3, mapOfArrays.get("groupA")[2]);
	}
}
