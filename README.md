# khm_json

Macro-based `Json.parse` / `Json.stringify` for Haxe with runtime type validation and map/enum support.

Take on [`tink_json`](https://github.com/haxetink/tink_json) idea with these differences:
- Much smaller runtime output of generated type checks
- Auto-pick compatible `@:from`/`@:to` abstract casts on `parse/stringify`
- No support for json-schema and cached values
- Comparable performance to `tink`
- `-D khm_json_strict` mode
- No dependencies
- Passes some `tink_json` tests (not a difference tho)

## Features

- **Supported Types**: Base types, `UInt`, `Null<T>`, `Array<T>`, `Vector<T>`, `StringMap<T>`, `IntMap<T>`, `DynamicAccess<T>`, `Date`, `Bytes`, `Option<T>`, `Either<L, R>`, `Dynamic`, `Any`.
- **Anonymous Structures**: Optional fields (`?field`), defaults (`@:default(val)`), field renames (`@:json("name")`).
- **Enums & Discriminated Unions**:
  - Simple enums (serialized as strings).
  - Parameterized enums (`Foo(a:Int, b:String)`).
  - Tagged unions (`@:json({type: "circle"}) Circle(radius:Float)`).
  - Mixed tagged/untagged constructors.
  - Presence-based markers (`@:json({marker: _})`).
- **Abstracts**:
  - Transparent unwrapping or mapping via `@:from` / `@:to`.
  - `@:enum abstract` / `enum abstract` support.
- **Custom Hooks**: `@:jsonParse(...)` and `@:jsonStringify(...)` on classes, abstracts, and typedef aliases.

## Installation

```sh
haxelib install khm_json
```

Or latest version from git:

```sh
haxelib git khm_json https://github.com/khmkit/khm_json
```

Add `--library khm_json` to your `.hxml` file.

## Basic Usage

```haxe
import khm.Json;

typedef User = {
	var id:Int;
	var name:String;
	var ?email:String;
	@:default(false) var isAdmin:Bool;
};

class Main {
	static function main() {
		final jsonStr = '{"id": 1, "name": "Alice", "isAdmin": true}';

		final user:User = Json.parse(jsonStr);
		trace(user.name); // "Alice"

		final output = Json.stringify(user);
		trace(output);
	}
}
```

`Json.parse` infers the target type from the expected type (a variable/return type annotation or a type check like `(Json.parse(jsonStr) : User)`).

## Parsing Rules

By default, `Json.parse` skips unknown fields, keeps the last value on duplicate keys, and reads enum abstracts as their underlying type. Errors throw a string with line and column numbers.

Use `-D khm_json_strict` for stricter parsing:

- Reject unknown fields in records and enums (including fields from other tagged constructors).
- Reject duplicate keys after unescaping (including in maps, `DynamicAccess`, `Dynamic`, and `Any`).
- Accept only declared values for enum abstracts (e.g. `var Login = "login"` requires `"login"`).
- Require finite floats, standard JSON whitespace, and escaped control characters (`U+0000`–`U+001F`).

## Reusing a Codec

To avoid regenerating macros when editing callers (especially with the Haxe compilation server), declare a codec alias next to your schema:

```haxe
import khm.JsonCodec;

typedef UserJson = JsonCodec<User>;
```

Then call `UserJson.parse(raw)` and `UserJson.stringify(user)` from other modules.
For one-way types, use `JsonDecoder<T>` or `JsonEncoder<T>` (from `khm.JsonCodec`).

## Examples

### 1. Field Renaming & Defaults

```haxe
typedef Config = {
	@:json("api_key") var apiKey:String;
	@:json("max_retries") @:default(3) var maxRetries:Int;
};
```

### 2. Enums & Tagged Unions

```haxe
enum Shape {
	@:json({kind: "circle"}) Circle(radius:Float);
	@:json({kind: "rect"}) Rectangle(width:Float, height:Float);
	Point(x:Float, y:Float);
}

// Circle(5.0) -> {"kind":"circle","radius":5}
// Point(1.0, 2.0) -> {"Point":{"x":1,"y":2}}
```

### 3. Abstracts with `@:from` and `@:to`

```haxe
class PointImpl {
	public var x:Float;
	public var y:Float;
	public function new(x:Float, y:Float) {
		this.x = x;
		this.y = y;
	}
}

@:forward
abstract Point(PointImpl) from PointImpl {
	public inline function new(x:Float, y:Float) {
		this = new PointImpl(x, y);
	}

	@:from public static inline function fromJson(obj:{x:Float, y:Float}):Point {
		return new Point(obj.x, obj.y);
	}

	@:to public inline function toJson():{x:Float, y:Float} {
		return {x: this.x, y: this.y};
	}
}
```

### 4. Custom Serialization Hooks

You can define custom parse and stringify logic using lambdas, static methods, or parser/writer helper classes:

```haxe
// Class-based hooks:
class CustomDateParser {
	public function new() {}
	public function parse(raw:{timestamp:Float}):CustomDate {
		return new CustomDate(raw.timestamp);
	}
}

class CustomDateWriter {
	public function new() {}
	public function prepare(date:CustomDate) {
		return {timestamp: date.time};
	}
}

@:jsonParse(CustomDateParser)
@:jsonStringify(CustomDateWriter)
class CustomDate {
	public var time:Float;
	public function new(time:Float) this.time = time;
}

// Or with inline lambdas / static functions:
@:jsonParse((raw:{alt:Float}) -> new Rocket(raw.alt))
@:jsonStringify((rocket:Rocket) -> {alt: rocket.altitude})
class Rocket {
	public var altitude:Float;
	public function new(alt:Float) this.altitude = alt;
}
```
