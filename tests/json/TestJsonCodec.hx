package tests.json;

import khm.Json;
import khm.JsonCodec;
import khm.JsonCodec.JsonDecoder;
import khm.JsonCodec.JsonEncoder;
import tests.json.TestJsonAbstracts.CustomDateClass;
import tests.json.TestJsonWriter.Rocket;
import utest.Assert;
import utest.Test;

private typedef CodecItem = {
	@:json("item_id") var id:Int;
	var ?note:String;
}

private typedef TreeItem = {id:Int, children:Array<TreeItem>};
private typedef ItemJson = JsonCodec<CodecItem>;
private typedef SameItemJson = JsonCodec<CodecItem>;
private typedef ItemsJson = JsonCodec<Array<CodecItem>>;
private typedef DateDecoder = JsonDecoder<CustomDateClass>;
private typedef RocketEncoder = JsonEncoder<Rocket>;

@:jsonParse((raw:String) -> Std.parseInt(raw))
@:jsonStringify((value:Int) -> Std.string(value))
private typedef TextId = Int;

private typedef IdJson = JsonCodec<TextId>;
private typedef IdsJson = JsonCodec<Array<TextId>>;

// Use separate records so parsing cannot resolve the encoder's field type first.
typedef IdRequest = {?id:TextId};
typedef IdResponse = {?id:TextId};
private typedef RequestJson = JsonDecoder<IdRequest>;
private typedef ResponseJson = JsonEncoder<IdResponse>;

class TestJsonCodec extends Test {
	public function testPrivateRecords() {
		final list:Array<CodecItem> = Json.parse('[{"item_id":7}]');
		Assert.equals(7, list[0].id);
		final tree:TreeItem = Json.parse('{"id":1,"children":[{"id":2,"children":[]}]}');
		Assert.equals(2, tree.children[0].id);
	}

	public function testRoundTrip() {
		final item = ItemJson.parse('{"item_id":7}');
		Assert.equals(7, item.id);
		Assert.isNull(item.note);
		Assert.equals('{"item_id":7}', SameItemJson.stringify(item));
		final items = ItemsJson.parse(ItemsJson.stringify([item, {id: 8, note: "ok"}]));
		Assert.equals(2, items.length);
		Assert.equals("ok", items[1].note);
	}

	public function testPrivateAliasHooks() {
		Assert.equals('"42"', IdJson.stringify(42));
		Assert.equals(42, IdJson.parse('"42"'));
		Assert.equals('["2","3"]', IdsJson.stringify([2, 3]));
		Assert.same([2, 3], IdsJson.parse('["2","3"]'));
	}

	public function testOptionalAliasParser() {
		Assert.equals(42, RequestJson.parse('{"id":"42"}').id);
		Assert.isNull(RequestJson.parse('{"id":null}').id);
	}

	public function testOptionalAliasWriter() {
		Assert.equals('{"id":"42"}', ResponseJson.stringify({id: 42}));
		Assert.equals('{}', ResponseJson.stringify({id: null}));
	}

	public function testValidation() {
		Assert.raises(() -> ItemJson.parse('{}'), String);
		Assert.raises(() -> ItemJson.parse('{"item_id":4294967296}'), String);
		Assert.raises(() -> ItemJson.parse('{"item_id":1} []'), String);
		#if khm_json_strict
		Assert.raises(() -> ItemJson.parse('{"item_id":1,"extra":2}'), String);
		Assert.raises(() -> ItemJson.parse('{"item_id":1,"item_id":2}'), String);
		#else
		Assert.equals(2, ItemJson.parse('{"item_id":1,"extra":2,"item_id":2}').id);
		#end
	}

	public function testOneWayHooks() {
		Assert.equals(1003.0, DateDecoder.parse('{"timestamp":3}').time);
		Assert.equals('{"alt":12}', RocketEncoder.stringify(new Rocket(12)));
	}
}
