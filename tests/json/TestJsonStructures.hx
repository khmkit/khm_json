package tests.json;

import khm.Json;
import utest.Assert;
import utest.Test;

typedef SimpleStruct = {
	name:String,
	age:Int,
	active:Bool
}

typedef OptionalStruct = {
	requiredId:Int,
	?optionalName:String,
	?optionalScore:Float
}

typedef DefaultStruct = {
	var id:Int;
	@:default(15) var foo:Int;
	@:default("default_val") var bar:String;
}

typedef NestedStruct = {
	header:{
		title:String, version:Int
	},
	data:{
		payload:String, ?extra:Int
	}
}

typedef RenamedStruct = {
	@:json("user_id") var id:Int;
	@:json("user_name") var name:String;
	@:json("is_active") @:default(true) var active:Bool;
}

private typedef WideRecord = {
	var count:Int;
	@:json("color_id") var color:Int;
	var contact:Int;
	var title:String;
	var total:Int;
	@:optional var tags:Array<String>;
	@:optional var username:String;
	@:optional var id:Int;
	@:optional var url:String;
	@:optional var userId:Int;
	@:optional var width:Int;
	@:optional var height:Int;
	@:optional var address:String;
	@:optional var avatar:String;
	@:optional var icon:String;
	@:optional var time:Int;
}

class TestJsonStructures extends Test {
	#if khm_json_strict
	public function testMultipleFieldMasks() {
		function parse(json:String) {
			final data:{
				?a01:Int,
				?a02:Int,
				?a03:Int,
				?a04:Int,
				?a05:Int,
				?a06:Int,
				?a07:Int,
				?a08:Int,
				?a09:Int,
				?a10:Int,
				?a11:Int,
				?a12:Int,
				?a13:Int,
				?a14:Int,
				?a15:Int,
				?a16:Int,
				?a17:Int,
				?a18:Int,
				?a19:Int,
				?a20:Int,
				?a21:Int,
				?a22:Int,
				?a23:Int,
				?a24:Int,
				?a25:Int,
				?a26:Int,
				?a27:Int,
				?a28:Int,
				?a29:Int,
				?a30:Int,
				?a31:Int,
				?a32:Int
			} = Json.parse(json);
			return data;
		}
		final data = parse('{"a31":3,"a01":1,"a30":2,"a32":4}');
		Assert.equals(1, data.a01);
		Assert.equals(3, data.a31);
		Assert.raises(() -> parse('{"a31":null,"a01":1,"a31":2}'), String);
	}
	#end

	public function testFinalAndMutableFields() {
		final data:{
			item:{final url:String;},
			other:{var url:String;}
		} = Json.parse('{"item":{"url":"a"},"other":{"url":"b"}}');
		Assert.equals("a", data.item.url);
		Assert.equals("b", data.other.url);
		data.other.url = "c";
		Assert.equals('{"url":"a"}', Json.stringify(data.item));
		Assert.equals('{"url":"c"}', Json.stringify(data.other));
	}

	public function testWideRequiredFields() {
		final data:WideRecord = Json.parse('{"total":2,"title":"ok","count":3,"contact":4,"color_id":5}');
		Assert.equals(3, data.count);
		Assert.equals(5, data.color);
		Assert.raises(() -> {
			final bad:WideRecord = Json.parse('{"total":2,"title":"ok","count":3,"contact":4}');
		}, String);
	}

	public function testDuplicateFields() {
		final json = '{"total":2,"title":"ok","count":1,"count":3,"contact":4,"color_id":5}';
		#if khm_json_strict
		Assert.raises(() -> {
			final bad:WideRecord = Json.parse(json);
		}, String);
		Assert.raises(() -> {
			final bad:OptionalStruct = Json.parse('{"requiredId":1,"optionalName":null,"optionalName":"ok"}');
		}, String);
		Assert.raises(() -> {
			final bad:RenamedStruct = Json.parse('{"user_id":1,"user_name":"n","is_active":true,"is_\\u0061ctive":false}');
		}, String);
		#else
		final result:WideRecord = Json.parse(json);
		Assert.equals(3, result.count);
		#end
	}

	public function testGroupedKeysWithEscapes() {
		final extra = #if khm_json_strict "" #else '"unknown":[1],' #end;
		final data:{
			a:Int,
			b:Int,
			cc:Int,
			ddd:Int,
			name:Int,
			other:Int,
			sixsix:Int,
			seventh:Int
		} = Json.parse('{${extra}"na\\u006de":4,"cc":2,"other":5,"a":1,"b":0,"ddd":3,"sixsix":6,"seventh":7}');
		Assert.equals(4, data.name);
		Assert.equals(7, data.seventh);
		Assert.equals(0, data.b);
	}

	public function testEmptyStructure() {
		final empty:{} = Json.parse("{}");
		Assert.notNull(empty);
	}

	public function testSimpleStructure() {
		final json = '{"name":"Alice","age":30,"active":true}';
		final s:SimpleStruct = Json.parse(json);
		Assert.equals("Alice", s.name);
		Assert.equals(30, s.age);
		Assert.isTrue(s.active);
	}

	public function testFieldOrderIndependenceAndWhitespace() {
		final json = '{\n  "active" : true,\n  "age" : 25,\n  "name" : "Bob"\n}';
		final s:SimpleStruct = Json.parse(json);
		Assert.equals("Bob", s.name);
		Assert.equals(25, s.age);
		Assert.isTrue(s.active);
	}

	public function testOptionalFields() {
		// When optional fields are present
		final jsonFull = '{"requiredId": 101, "optionalName": "Test", "optionalScore": 99.5}';
		final s1:OptionalStruct = Json.parse(jsonFull);
		Assert.equals(101, s1.requiredId);
		Assert.equals("Test", s1.optionalName);
		Assert.isTrue(Math.abs(s1.optionalScore - 99.5) < 0.001);

		// When optional fields are omitted
		final jsonPartial = '{"requiredId": 202}';
		final s2:OptionalStruct = Json.parse(jsonPartial);
		Assert.equals(202, s2.requiredId);
		Assert.isNull(s2.optionalName);
	}

	public function testDefaultValues() {
		final jsonEmpty = '{"id": 1}';
		final d:DefaultStruct = Json.parse(jsonEmpty);
		Assert.equals(1, d.id);
		Assert.equals(15, d.foo);
		Assert.equals("default_val", d.bar);

		final jsonOverride = '{"id": 2, "foo": 99, "bar": "custom"}';
		final d2:DefaultStruct = Json.parse(jsonOverride);
		Assert.equals(2, d2.id);
		Assert.equals(99, d2.foo);
		Assert.equals("custom", d2.bar);
	}

	#if khm_json_strict
	public function testUnknownFieldsRejected() {
		Assert.raises(() -> {
			final data:{} = Json.parse('{"extra":true}');
		}, String);
		Assert.raises(() -> {
			final data:NestedStruct = Json.parse('{"header":{"title":"t","version":1,"other":1},"data":{"payload":"a"}}');
		}, String);
		Assert.raises(() -> {
			final data:WideRecord = Json.parse('{"total":2,"title":"ok","count":3,"contact":4,"color_id":5,"color":1}');
		}, String);
	}
	#else
	public function testUnknownFieldsIgnored() {
		final jsonWithExtra = '{"name":"Charlie","unknown1":123,"age":40,"unknown2":{"x":1},"active":false}';
		final s:SimpleStruct = Json.parse(jsonWithExtra);
		Assert.equals("Charlie", s.name);
		Assert.equals(40, s.age);
		Assert.isFalse(s.active);
	}

	public function testSkipNestedValuesAndEscapedStrings() {
		final json = '{"text":"a\\"b\\\\","data":[{"a":[null,true,{},"]}\\"["]},[]],' +
			'"meta":{"items":[{},{"id":99}]},"scale":-1.25e+3, "requiredId":7}';
		final result:OptionalStruct = Json.parse(json);
		Assert.equals(7, result.requiredId);
	}

	public function testSkippedStringBoundaries() {
		for (prefix in ["", "Ключ🧩"]) {
			final extra = Json.stringify([prefix + '\\"}]', prefix + '\\\\', '[]']);
			final result:OptionalStruct = Json.parse('{"extra":$extra,"requiredId":7}');
			Assert.equals(7, result.requiredId);
		}
	}
	#end

	public function testNestedStructures() {
		final json = '{"header":{"title":"Config","version":2},"data":{"payload":"Hello World"}}';
		final n:NestedStruct = Json.parse(json);
		Assert.equals("Config", n.header.title);
		Assert.equals(2, n.header.version);
		Assert.equals("Hello World", n.data.payload);
		Assert.isNull(n.data.extra);
	}

	public function testJsonRenameMeta() {
		final json = '{"user_id": 42, "user_name": "Alice"}';
		final u:RenamedStruct = Json.parse(json);
		Assert.equals(42, u.id);
		Assert.equals("Alice", u.name);
		Assert.isTrue(u.active);

		final jsonOverride = '{"user_id": 100, "user_name": "Bob", "is_active": false}';
		final u2:RenamedStruct = Json.parse(jsonOverride);
		Assert.equals(100, u2.id);
		Assert.equals("Bob", u2.name);
		Assert.isFalse(u2.active);
	}
}
