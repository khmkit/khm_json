package khm;

/** Declare a concrete alias next to the schema, e.g. `typedef UserJson = JsonCodec<User>`. **/
@:genericBuild(khm.json.JsonCodecMacro.build())
class JsonCodec<T> {}

/** Generates only `parse(raw:String):T`. **/
@:genericBuild(khm.json.JsonCodecMacro.build("parse"))
class JsonDecoder<T> {}

/** Generates only `stringify(value:T):String`. **/
@:genericBuild(khm.json.JsonCodecMacro.build("stringify"))
class JsonEncoder<T> {}
