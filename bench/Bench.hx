package bench;

import khm.Json;

class PointImpl {
	public var x:Float;
	public var y:Float;

	public inline function new(x:Float, y:Float) {
		this.x = x;
		this.y = y;
	}
}

@:forward
abstract Point(PointImpl) from PointImpl {
	public inline function new(x:Float, y:Float) {
		this = new PointImpl(x, y);
	}

	@:from static inline function fromFloat(f:Float):Point {
		return new Point(f, f);
	}

	@:from public static inline function fromJson(obj:{x:Float, y:Float}):Point {
		return new Point(obj.x, obj.y);
	}

	@:to public inline function toJson():{x:Float, y:Float} {
		return {x: this.x, y: this.y};
	}
}

class RectImpl extends PointImpl {
	public var w:Float;
	public var h:Float;

	public inline function new(x:Float, y:Float, w:Float, h:Float) {
		super(x, y);
		this.w = w;
		this.h = h;
	}
}

@:forward
abstract Rect(RectImpl) from RectImpl {
	public inline function new(x:Float, y:Float, w:Float, h:Float) {
		this = new RectImpl(x, y, w, h);
	}

	@:from public static inline function fromJson(obj:{
		x:Float,
		y:Float,
		w:Float,
		h:Float
	}):Rect {
		return new Rect(obj.x, obj.y, obj.w, obj.h);
	}

	@:to public inline function toJson():{
		x:Float,
		y:Float,
		w:Float,
		h:Float
	} {
		return {
			x: this.x,
			y: this.y,
			w: this.w,
			h: this.h
		};
	}
}

typedef DotJson = {
	pos:Point,
	prevPos:Point,
	fixed:Bool,
	gravity:Point,
}

typedef ConstraintJson = {
	indexA:Int,
	indexB:Int,
	stiffness:Float,
	isEdge:Bool,
}

typedef BodyJson = {
	dots:Array<DotJson>,
	constraints:Array<ConstraintJson>,
	joints:Array<ConstraintJson>,
	fixed:Bool,
	layers:Int,
	ignoreLayers:Int,
	?state:{}
}

typedef MapJson = {
	staticBodies:Array<BodyJson>,
	playerPos:Point,
	iterations:Int,
	gravity:Point,
	?bounds:Rect
}

#if tink_json
typedef TinkDotJson = {
	pos:{x:Float, y:Float},
	prevPos:{x:Float, y:Float},
	fixed:Bool,
	gravity:{x:Float, y:Float}
}

typedef TinkBodyJson = {
	dots:Array<TinkDotJson>,
	constraints:Array<ConstraintJson>,
	joints:Array<ConstraintJson>,
	fixed:Bool,
	layers:Int,
	ignoreLayers:Int,
	?state:{}
}

typedef TinkMapJson = {
	staticBodies:Array<TinkBodyJson>,
	playerPos:{x:Float, y:Float},
	iterations:Int,
	gravity:{x:Float, y:Float},
	?bounds:{
		x:Float,
		y:Float,
		w:Float,
		h:Float
	}
}
#end

class Bench {
	static function generateMapJson(numBodies:Int, dotsPerBody:Int):String {
		final bodies:Array<BodyJson> = [];
		for (b in 0...numBodies) {
			final dots:Array<DotJson> = [];
			for (d in 0...dotsPerBody) {
				dots.push({
					pos: new Point(d * 12.5, b * 25.0),
					prevPos: new Point(d * 12.5 - 0.5, b * 25.0 - 0.25),
					fixed: d == 0,
					gravity: new Point(0.0, 9.81)
				});
			}
			final constraints:Array<ConstraintJson> = [];
			for (c in 0...dotsPerBody - 1) {
				constraints.push({
					indexA: c,
					indexB: c + 1,
					stiffness: 0.9,
					isEdge: true
				});
			}
			bodies.push({
				dots: dots,
				constraints: constraints,
				joints: [],
				fixed: b == 0,
				layers: 1,
				ignoreLayers: 0
			});
		}

		final map:MapJson = {
			staticBodies: bodies,
			playerPos: new Point(150.0, 300.0),
			iterations: 15,
			gravity: new Point(0.0, 9.81),
			bounds: new Rect(0.0, 0.0, 3840.0, 2160.0)
		};

		return haxe.Json.stringify(map);
	}

	static function formatRow(label:String, timeMs:Float, iters:Int, baselineMs:Float):String {
		final opsSec = Math.round(iters / (timeMs / 1000.0));
		final avgUs = (timeMs * 1000.0 / iters);
		final paddedLabel = StringTools.rpad(label, " ", 24);
		final timeStr = StringTools.lpad(Math.round(timeMs * 10) / 10 + " ms", " ", 10);
		final opsStr = StringTools.lpad(opsSec + " ops/s", " ", 14);
		final avgStr = StringTools.lpad(Math.round(avgUs * 10) / 10 + " μs/op", " ", 14);
		final ratio = timeMs / baselineMs;
		final ratioStr = (ratio == 1.0) ? " (1.0x - baseline)" : (ratio < 1.0) ? ' (${Math.round(10.0 / ratio) / 10}x faster)' : ' (${Math.round(ratio * 10) / 10}x slower)';
		return '$paddedLabel | $timeStr | $opsStr | $avgStr |$ratioStr';
	}

	static function runBench(name:String, jsonStr:String, iterations:Int) {
		#if sys
		Sys.println('========================================================================');
		Sys.println('BENCHMARK: $name (Payload: ${jsonStr.length} bytes, Iterations: $iterations)');
		Sys.println('========================================================================');
		#else
		trace('========================================================================');
		trace('BENCHMARK: $name (Payload: ${jsonStr.length} bytes, Iterations: $iterations)');
		trace('========================================================================');
		#end

		// Warmup
		for (_ in 0...20) {
			final r0:MapJson = Json.parse(jsonStr);
			#if tink_json
			final r1:TinkMapJson = tink.Json.parse(jsonStr);
			#end
			final r3:Dynamic = haxe.Json.parse(jsonStr);
		}

		// 1. khm.Json
		var jsonSum = 0.0;
		final t0 = haxe.Timer.stamp();
		for (_ in 0...iterations) {
			final r:MapJson = Json.parse(jsonStr);
			jsonSum += r.playerPos.x + r.staticBodies.length;
		}
		final jsonTime = (haxe.Timer.stamp() - t0) * 1000.0;

		#if tink_json
		// 2. tink_json
		var tinkSum = 0.0;
		final t1 = haxe.Timer.stamp();
		for (_ in 0...iterations) {
			final r:TinkMapJson = tink.Json.parse(jsonStr);
			tinkSum += r.playerPos.x + r.staticBodies.length;
		}
		final tinkTime = (haxe.Timer.stamp() - t1) * 1000.0;
		#end

		// 3. haxe.Json.parse (raw untyped baseline)
		var rawSum = 0.0;
		final t2 = haxe.Timer.stamp();
		for (_ in 0...iterations) {
			final r:Dynamic = haxe.Json.parse(jsonStr);
			final bodies:Array<Dynamic> = r.staticBodies;
			rawSum += (r.playerPos.x : Float) + bodies.length;
		}
		final rawTime = (haxe.Timer.stamp() - t2) * 1000.0;

		#if sys
		Sys.println(formatRow("khm.Json.parse", jsonTime, iterations, jsonTime));
		#if tink_json
		Sys.println(formatRow("tink.Json.parse", tinkTime, iterations, jsonTime));
		#end
		Sys.println(formatRow("haxe.Json.parse (raw)", rawTime, iterations, jsonTime));
		Sys.println('');
		#else
		trace(formatRow("khm.Json.parse", jsonTime, iterations, jsonTime));
		#if tink_json
		trace(formatRow("tink.Json.parse", tinkTime, iterations, jsonTime));
		#end
		trace(formatRow("haxe.Json.parse (raw)", rawTime, iterations, jsonTime));
		trace('');
		#end
	}

	public static function main() {
		final smallJson = generateMapJson(1, 4); // ~750 bytes
		final mediumJson = generateMapJson(10, 8); // ~12.5 KB
		final largeJson = generateMapJson(50, 16); // ~125 KB

		runBench("Small Map (1 body, 4 dots)", smallJson, 10000);
		runBench("Medium Map (10 bodies, 8 dots)", mediumJson, 2000);
		runBench("Large Map (50 bodies, 16 dots)", largeJson, 300);
	}
}
