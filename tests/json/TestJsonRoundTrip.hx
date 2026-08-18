package tests.json;

import haxe.DynamicAccess;
import haxe.ds.Either;
import haxe.ds.IntMap;
import haxe.ds.Option;
import haxe.ds.StringMap;
import haxe.ds.Vector;
import haxe.io.Bytes;
import khm.Json;
import tests.json.TestJsonWriter;
import tests.types.CompileCheck;
import tests.types.Types;
import utest.Assert;
import utest.Test;

typedef NestedUser = {
	name:String,
	age:Int,
	scores:Array<Float>,
	metadata:StringMap<String>,
	?active:Bool
}

typedef Cons<T> = Null<{
	head:T,
	?tail:Cons<T>
}>;

enum NestedWithAlias {
	@:json({type: "fn"}) Custom(custom:{@:json("function") var signature:String;});
}

enum TaggedFields {
	@:json({kind: "item"}) Item(data:{
		@:json("label") var name:Option<String>;
		@:optional var count:Int;
	});
	@:json({kind: "flag"}) Flag(enabled:Bool, ?code:Int);
	Plain(?code:Int);
}

enum TaggedScalars {
	@:json({kind: "stats"}) Stats(data:{?count:Int, ?active:Bool, ?weight:Float});
}

enum NestedOption {
	@:json({kind: "nested"}) Nested(data:{value:Option<Option<Int>>});
}

enum ColorRgb {
	Red;
	Green;
	Blue;
	Custom(r:Int, g:Int, b:Int);
}

enum MixedShape {
	@:json({type: "circle"})
	Circle(radius:Float);
	Square(side:Float);
	None;
}

enum CollisionEnum {
	@:json({kind: "circle"})
	ColCircle(radius:Float);
	@:json({kind: "sphere"})
	ColSphere(radius:Float);
}

enum ExternalMarkerEnum {
	@:json({marker: _})
	WithMarker(val:Int);
	@:json({empty: _}) Empty;
	@:json({detail: _}) Detail(data:{id:Int});
}

enum FloatTagEnum {
	@:json({version: 1.5})
	Version1_5(name:String);
	@:json({version: 2.0})
	Version2_0(name:String);
}

class TestJsonRoundTrip extends Test {
	public function testPrimitiveRoundTrip() {
		final s = "Hello, \"world\"!\n\t\\";
		final sOut:String = Json.parse(Json.stringify(s));
		Assert.equals(s, sOut);

		final i = 123456;
		final iOut:Int = Json.parse(Json.stringify(i));
		Assert.equals(i, iOut);

		final f = 9876.543;
		final fOut:Float = Json.parse(Json.stringify(f));
		Assert.isTrue(Math.abs(f - fOut) < 0.0001);

		final b = true;
		final bOut:Bool = Json.parse(Json.stringify(b));
		Assert.isTrue(bOut);
	}

	public function testCollectionsRoundTrip() {
		final arr = [10, 20, 30, 40, 50];
		final arrOut:Array<Int> = Json.parse(Json.stringify(arr));
		Assert.equals(arr.length, arrOut.length);
		for (idx in 0...arr.length) {
			Assert.equals(arr[idx], arrOut[idx]);
		}

		final map = new StringMap<Int>();
		map.set("alpha", 1);
		map.set("beta", 2);
		final mapOut:StringMap<Int> = Json.parse(Json.stringify(map));
		Assert.equals(1, mapOut.get("alpha"));
		Assert.equals(2, mapOut.get("beta"));

		final intMap = new IntMap<String>();
		intMap.set(100, "hundred");
		intMap.set(200, "two hundred");
		final intMapOut:IntMap<String> = Json.parse(Json.stringify(intMap));
		Assert.equals("hundred", intMapOut.get(100));
		Assert.equals("two hundred", intMapOut.get(200));
	}

	public function testEitherValues() {
		final values:Array<Either<String, Int>> = [Left("ok"), Right(-42)];
		Assert.equals('["ok",-42]', Json.stringify(values));
		final decoded:Array<Either<String, Int>> = Json.parse(Json.stringify(values));
		Assert.same(values, decoded);
		final obj:Either<String, {id:Int}> = Right({id: 7});
		final read:Either<String, {id:Int}> = Json.parse(Json.stringify(obj));
		Assert.same(obj, read);
		final named:Either<Null<Int>, {Left:{id:Int}}> = Json.parse('{"Left":{"id":7}}');
		Assert.same(Right({Left: {id: 7}}), named);
		Assert.equals('{"Left":{"id":7}}', Json.stringify(named));
		final nullable:Either<Null<Int>, Bool> = Json.parse("null");
		Assert.same(Left(null), nullable);
		final array:Either<Array<Int>, Null<Bool>> = Json.parse(" [1,2]");
		Assert.same(Left([1, 2]), array);
		final flag:Either<Bool, String> = Json.parse("false");
		Assert.same(Left(false), flag);
		final empty:Either<String, Int> = null;
		Assert.equals("null", Json.stringify(empty));
		final outer:Null<Either<String, Int>> = Json.parse("null");
		Assert.isNull(outer);
		for (json in ['{"Right":{"v":1}}', "true"]) {
			Assert.raises(() -> {
				final bad:Either<String, Int> = Json.parse(json);
			}, String);
		}
	}

	public function testAmbiguousEither() {
		final numbers = CompileCheck.error((Json.parse("1") : Either<Int, Float>));
		final records = CompileCheck.error((Json.parse("{}") : Either<{a:Int}, {b:Int}>));
		final nullable = CompileCheck.error((Json.parse("null") : Either<Null<Int>,
			Null<Bool>>));
		final outer = CompileCheck.error((Json.parse("null") : Null<Either<Null<Int>,
			String>>));
		final field = CompileCheck.error((Json.parse("{}") : {
			?key: Either<String, Null<Int>>
		}));
		final option = CompileCheck.error((Json.parse("{}") : {
			key: Option<Either<Null<Int>, String>>
		}));
		for (message in [numbers, records, nullable, outer, field, option])
			Assert.stringContains("Ambiguous Either", message);
	}

	public function testOptionFields() {
		final missing:{value:Option<String>} = Json.parse('{}');
		Assert.isTrue(missing.value == None);
		Assert.equals('{}', Json.stringify(missing));

		for (json in ['{"value":"ok"}', '{"value":null}']) {
			final data:{value:Option<String>} = Json.parse(json);
			Assert.equals(json, Json.stringify(data));
		}

		final data:{count:Option<Int>, ?enabled:Option<Bool>} = Json.parse('{"count":0,"enabled":false}');
		Assert.equals('{"count":0,"enabled":false}', Json.stringify(data));
		final nullable:{value:Option<Null<Int>>} = Json.parse('{"value":null}');
		Assert.equals('{"value":null}', Json.stringify(nullable));
		Assert.raises(() -> {
			final invalid:{value:Option<Int>} = Json.parse('{"value":null}');
		}, String);
	}

	public function testOptionEnum() {
		final some:Option<Int> = Json.parse('{"Some":{"v":42}}');
		Assert.equals('{"Some":{"v":42}}', Json.stringify(some));
		final renamed = '{"Some":{"v":{"key":"ok"}}}';
		final record:Option<{@:json("key") var name:String;}> = Json.parse(renamed);
		Assert.equals(renamed, Json.stringify(record));

		final json = '["None",{"Some":{"v":"ok"}},{"Some":{"v":null}}]';
		final values:Array<Option<String>> = Json.parse(json);
		Assert.equals(json, Json.stringify(values));
	}

	public function testComplexStructRoundTrip() {
		final meta = new StringMap<String>();
		meta.set("role", "admin");
		meta.set("dept", "engineering");

		final user:NestedUser = {
			name: "Alice",
			age: 30,
			scores: [95.5, 98.0, 100.0],
			metadata: meta,
			active: true
		};

		final userOut:NestedUser = Json.parse(Json.stringify(user));
		Assert.equals(user.name, userOut.name);
		Assert.equals(user.age, userOut.age);
		Assert.equals(user.scores.length, userOut.scores.length);
		Assert.equals("admin", userOut.metadata.get("role"));
		Assert.equals("engineering", userOut.metadata.get("dept"));
		Assert.isTrue(userOut.active);
	}

	public function testEnumRoundTrip() {
		final c1:ColorRgb = Red;
		final c1Out:ColorRgb = Json.parse(Json.stringify(c1));
		Assert.equals(Red, c1Out);

		final c2:ColorRgb = Custom(255, 128, 0);
		final c2Out:ColorRgb = Json.parse(Json.stringify(c2));
		switch c2Out {
			case Custom(r, g, b):
				Assert.equals(255, r);
				Assert.equals(128, g);
				Assert.equals(0, b);
			default:
				Assert.fail("Expected Custom constructor");
		}
	}

	public function testPointAndRectRoundTrip() {
		final pt:Point = new Point(12.5, 25.0);
		final ptOut:Point = Json.parse(Json.stringify(pt));
		Assert.equals(12.5, ptOut.x);
		Assert.equals(25.0, ptOut.y);

		final rect:Rect = new Rect(10.0, 20.0, 300.0, 400.0);
		final rectOut:Rect = Json.parse(Json.stringify(rect));
		Assert.equals(10.0, rectOut.x);
		Assert.equals(20.0, rectOut.y);
		Assert.equals(300.0, rectOut.w);
		Assert.equals(400.0, rectOut.h);
	}

	public function testTaggedRecordFields() {
		final missing:TaggedFields = Json.parse('{"kind":"item"}');
		Assert.equals('{"kind":"item"}', Json.stringify(missing));
		switch missing {
			case Item(data):
				Assert.isTrue(data.name == None);
				Assert.isNull(data.count);
			default:
				Assert.fail();
		}
		for (json in ['{"kind":"item","label":"ok"}', '{"kind":"item","label":null}']) {
			final item:TaggedFields = Json.parse(json);
			Assert.equals(json, Json.stringify(item));
		}
		final zero:TaggedFields = Json.parse('{"count":0,"kind":"item"}');
		Assert.equals('{"kind":"item","count":0}', Json.stringify(zero));
	}

	public function testOptionalTaggedScalars() {
		for (json in ['{"kind":"stats"}', '{"count":null,"active":null,"weight":null,"kind":"stats"}']) {
			final item:TaggedScalars = Json.parse(json);
			switch item {
				case Stats(data):
					Assert.isNull(data.count);
					Assert.isNull(data.active);
					Assert.isNull(data.weight);
			}
			Assert.equals('{"kind":"stats"}', Json.stringify(item));
		}
		final zero:TaggedScalars = Json.parse('{"kind":"stats","count":0,"active":false,"weight":0}');
		Assert.same(Stats({count: 0, active: false, weight: 0.0}), zero);
	}

	public function testTaggedOptionValues() {
		final literal = TaggedFields.Item({name: Some("None"), count: null});
		final json = '{"kind":"item","label":"None"}';
		Assert.equals(json, Json.stringify(literal));
		final read:TaggedFields = Json.parse(json);
		Assert.same(literal, read);
		Assert.raises(() -> {
			final bad:TaggedFields = Json.parse('{"kind":"item","label":{"Some":{"v":"old"}}}');
		}, String);
		final nested = NestedOption.Nested({value: Some(None)});
		Assert.equals('{"kind":"nested","value":"None"}', Json.stringify(nested));
		final decoded:NestedOption = Json.parse(Json.stringify(nested));
		Assert.same(nested, decoded);
	}

	public function testExplicitNullEnumFields() {
		final item:TaggedFields = Json.parse('{"kind":"item","count":null}');
		Assert.equals('{"kind":"item"}', Json.stringify(item));
		final tagged:TaggedFields = Json.parse('{"kind":"flag","enabled":true,"code":null}');
		Assert.same(Flag(true), tagged);
		final wrapped:TaggedFields = Json.parse('{"Plain":{"code":null}}');
		Assert.same(Plain(), wrapped);
	}

	public function testTaggedEnumRoundTrip() {
		final it1:Item = Sword({max: 10});
		final it1Out:Item = Json.parse(Json.stringify(it1));
		switch it1Out {
			case Sword(d):
				Assert.equals(10, d.max);
			default:
				Assert.fail("Expected Sword");
		}

		final it2:Item = Staff(0.5, 20);
		final it2Out:Item = Json.parse(Json.stringify(it2));
		switch it2Out {
			case Staff(b, m):
				Assert.equals(0.5, b);
				Assert.equals(20, m);
			default:
				Assert.fail("Expected Staff");
		}

		final p1:PresenceShape = Circle({radius: 2.5});
		final p1Out:PresenceShape = Json.parse(Json.stringify(p1));
		switch p1Out {
			case Circle(c):
				Assert.equals(2.5, c.radius);
			default:
				Assert.fail("Expected Circle");
		}

		final p2:PresenceOnly = Empty;
		final p2Out:PresenceOnly = Json.parse(Json.stringify(p2));
		switch p2Out {
			case Empty:
				Assert.pass();
			default:
				Assert.fail("Expected Empty");
		}
	}

	public function testMixedTaggedUntaggedRoundTrip() {
		final c:MixedShape = Circle(12.5);
		final cOut:MixedShape = Json.parse(Json.stringify(c));
		switch cOut {
			case Circle(r):
				Assert.equals(12.5, r);
			default:
				Assert.fail("Expected Circle");
		}

		final s:MixedShape = Square(42.0);
		final sOut:MixedShape = Json.parse(Json.stringify(s));
		switch sOut {
			case Square(side):
				Assert.equals(42.0, side);
			default:
				Assert.fail("Expected Square");
		}

		final n:MixedShape = None;
		final nOut:MixedShape = Json.parse(Json.stringify(n));
		switch nOut {
			case None:
				Assert.pass();
			default:
				Assert.fail("Expected None");
		}
	}

	#if khm_json_strict
	public function testTaggedEnumFields() {
		final circle:MixedShape = Json.parse('{"radius":3,"type":"circle"}');
		Assert.same(Circle(3), circle);
		for (json in [
			'{"type":"circle","radius":3,"unknown":0}',
			'{"type":"circle","radius":3,"type":"circle"}',
			'{"radius":1,"type":"circle","\\u0072adius":2}',
			'{"Square":{"side":2,"side":4}}',
			'{"Square":{"side":2,"extra":4}}',
			'{"Square":{"side":2},"None":null}',
			'{"radius":3,"Square":{"side":2},"type":"circle"}'
		]) {
			Assert.raises(() -> {
				final bad:MixedShape = Json.parse(json);
			}, String);
		}
		Assert.raises(() -> {
			final bad:PresenceShape = Json.parse('{"v":"1","type":"circle","radius":1,"h":3}');
		}, String);
		Assert.raises(() -> {
			final bad:PresenceOnly = Json.parse('{"kind":"msg","payload":"v","empty":true}');
		}, String);
		Assert.raises(() -> {
			final bad:PresenceOnly = Json.parse('{"kind":"msg","empty":"true"}');
		}, String);
		Assert.raises(() -> {
			final bad:PresenceShape = Json.parse('{"v":1,"type":"circle","radius":1}');
		}, String);
	}
	#end

	public function testFieldCollisionRoundTrip() {
		final c:CollisionEnum = ColCircle(5.5);
		final cOut:CollisionEnum = Json.parse(Json.stringify(c));
		switch cOut {
			case ColCircle(r):
				Assert.equals(5.5, r);
			default:
				Assert.fail("Expected ColCircle");
		}

		final s:CollisionEnum = ColSphere(9.5);
		final sOut:CollisionEnum = Json.parse(Json.stringify(s));
		switch sOut {
			case ColSphere(r):
				Assert.equals(9.5, r);
			default:
				Assert.fail("Expected ColSphere");
		}
	}

	public function testExternalMarkerRoundTrip() {
		final parsed:ExternalMarkerEnum = Json.parse('{"marker":false,"val":123}');
		Assert.same(WithMarker(123), parsed);
		Assert.equals('{"marker":true,"val":123}', Json.stringify(parsed));

		final values:Array<ExternalMarkerEnum> = [parsed, Empty, Detail({id: 42})];
		final decoded:Array<ExternalMarkerEnum> = Json.parse(Json.stringify(values));
		Assert.same(values, decoded);
	}

	public function testFloatValuedTagsRoundTrip() {
		final v1:FloatTagEnum = Version1_5("beta");
		final v1Out:FloatTagEnum = Json.parse(Json.stringify(v1));
		switch v1Out {
			case Version1_5(name):
				Assert.equals("beta", name);
			default:
				Assert.fail("Expected Version1_5");
		}

		final v2:FloatTagEnum = Version2_0("release");
		final v2Out:FloatTagEnum = Json.parse(Json.stringify(v2));
		switch v2Out {
			case Version2_0(name):
				Assert.equals("release", name);
			default:
				Assert.fail("Expected Version2_0");
		}
	}

	public function testBytesRoundTrip() {
		final b = Bytes.alloc(256);
		for (i in 0...256) {
			b.set(i, i & 255);
		}
		final bOut:Bytes = Json.parse(Json.stringify(b));
		Assert.equals(b.length, bOut.length);
		for (i in 0...256) {
			Assert.equals(b.get(i), bOut.get(i));
		}
	}

	public function testDateRoundTrip() {
		final d = new Date(2025, 5, 5, 12, 30, 0);
		final dOut:Date = Json.parse(Json.stringify(d));
		Assert.equals(Math.floor(d.getTime() / 1000), Math.floor(dOut.getTime() / 1000));
	}

	public function testDynamicAccessRoundTrip() {
		final da:DynamicAccess<Int> = {
			"alpha": 10,
			"beta": 20,
			"gamma": 30
		};
		final daOut:DynamicAccess<Int> = Json.parse(Json.stringify(da));
		Assert.equals(10, daOut.get("alpha"));
		Assert.equals(20, daOut.get("beta"));
		Assert.equals(30, daOut.get("gamma"));
	}

	public function testConsRoundTrip() {
		final l:Cons<Int> = {
			head: 4,
			tail: {
				head: 3,
				tail: {
					head: 2,
					tail: null
				}
			}
		};
		final lOut:Cons<Int> = Json.parse(Json.stringify(l));
		Assert.equals(4, lOut.head);
		Assert.equals(3, lOut.tail.head);
		Assert.equals(2, lOut.tail.tail.head);
		Assert.isNull(lOut.tail.tail.tail);
	}

	public function testNestedWithAliasRoundTrip() {
		final c:NestedWithAlias = Custom({signature: "() -> Void"});
		final cOut:NestedWithAlias = Json.parse(Json.stringify(c));
		switch cOut {
			case Custom(custom):
				Assert.equals("() -> Void", custom.signature);
		}
	}
}
