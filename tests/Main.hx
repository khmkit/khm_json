package tests;

import utest.Runner;
import utest.ui.text.PrintReport;

class Main {
	public static function main() {
		final runner = new Runner();
		runner.addCases(tests.json);
		new PrintReport(runner);
		#if (sys || nodejs)
		var failed = false;
		runner.onProgress.add(o -> {
			for (a in o.result.assertations) switch a {
				case Success(_), Warning(_), Ignore(_):
				case _: failed = true;
			}
		});
		#if sys
		runner.onComplete.add(_ -> Sys.exit(failed ? 1 : 0));
		#elseif nodejs
		runner.onComplete.add(_ -> js.Node.process.exit(failed ? 1 : 0));
		#end
		#end
		runner.run();
	}
}
