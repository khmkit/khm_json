package tests.types;

class Types {}

class IPointImpl {
	public var x:Int;
	public var y:Int;

	public inline function new(x:Int, y:Int) {
		this.x = x;
		this.y = y;
	}

	public inline function equals(other:IPoint):Bool {
		return x == other.x && y == other.y;
	}

	public function toString():String {
		return "{" + x + "," + y + "}";
	}
}

@:forward
abstract IPoint(IPointImpl) from IPointImpl {
	public inline function new(x:Int, y:Int) {
		this = new IPointImpl(x, y);
	}

	@:from public static inline function fromJson(obj:{x:Int, y:Int}):IPoint {
		return new IPoint(obj.x, obj.y);
	}

	public inline function equals(other:IPoint):Bool {
		return this.equals(other);
	}
}

class PointImpl {
	public var x:Float;
	public var y:Float;

	public inline function new(x:Float, y:Float) {
		this.x = x;
		this.y = y;
	}

	public inline function equals(other:Point):Bool {
		return x == other.x && y == other.y;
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

	public inline function equals(other:Point):Bool {
		return this.equals(other);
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

	public inline function equalsRect(other:Rect):Bool {
		return x == other.x && y == other.y && w == other.w && h == other.h;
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

	public inline function equals(other:Rect):Bool {
		return this.equalsRect(other);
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
	bounds:Rect
}
