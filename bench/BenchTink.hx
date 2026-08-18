package bench;

import khm.Json;

typedef BlubData = {
	blub:Array<{
		foo:Array<{
			bar:Array<Float>
		}>
	}>
};

typedef GithubUser = {
	login:String,
	id:Int,
	avatar_url:String,
	gravatar_id:String,
	url:String,
	html_url:String,
	followers_url:String,
	following_url:String,
	gists_url:String,
	starred_url:String,
	subscriptions_url:String,
	organizations_url:String,
	repos_url:String,
	events_url:String,
	received_events_url:String,
	type:String,
	site_admin:Bool
};

typedef GithubRepo = {
	var id:Int;
	var name:String;
	var full_name:String;
	var owner:GithubUser;
	@:json("private") var isPrivate:Bool;
	var html_url:String;
	var description:String;
	var fork:Bool;
	var url:String;
	var forks_url:String;
	var keys_url:String;
	var collaborators_url:String;
	var teams_url:String;
	var hooks_url:String;
	var issue_events_url:String;
	var events_url:String;
	var assignees_url:String;
	var branches_url:String;
	var tags_url:String;
	var blobs_url:String;
	var git_tags_url:String;
	var git_refs_url:String;
	var trees_url:String;
	var statuses_url:String;
	var languages_url:String;
	var stargazers_url:String;
	var contributors_url:String;
	var subscribers_url:String;
	var subscription_url:String;
	var commits_url:String;
	var git_commits_url:String;
	var comments_url:String;
	var issue_comment_url:String;
	var contents_url:String;
	var compare_url:String;
	var merges_url:String;
	var archive_url:String;
	var downloads_url:String;
	var issues_url:String;
	var pulls_url:String;
	var milestones_url:String;
	var notifications_url:String;
	var labels_url:String;
	var releases_url:String;
	var deployments_url:String;
	var created_at:String;
	var updated_at:String;
	var pushed_at:String;
	var git_url:String;
	var ssh_url:String;
	var clone_url:String;
	var svn_url:String;
	@:optional var homepage:String;
	var size:Int;
	var stargazers_count:Int;
	var watchers_count:Int;
	var language:String;
	var has_issues:Bool;
	var has_downloads:Bool;
	var has_wiki:Bool;
	var has_pages:Bool;
	var forks_count:Int;
	@:optional var mirror_url:String;
	var open_issues_count:Int;
	var forks:Int;
	var open_issues:Int;
	var watchers:Int;
	var default_branch:String;
	var organization:GithubUser;
	var network_count:Int;
	var subscribers_count:Int;
};

class BenchTink {
	static function log(s:String) {
		#if (sys || nodejs)
		Sys.println(s);
		#else
		trace(s);
		#end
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

	static function runBlubBenchmark(iterations:Int) {
		final blubObj:BlubData = {
			blub: [
				{foo: [{bar: [4.0, 4.5, 4.75]}]},
				{foo: [{bar: [5.0, 5.25, 5.5]}]},
				{foo: [{bar: [6.0, 6.1, 6.2]}]}
			]
		};

		final jsonStr = Json.stringify(blubObj);

		log('========================================================================');
		log('BENCHMARK: Tink Nested Blub (Payload: ${jsonStr.length} bytes, Iterations: $iterations)');
		log('========================================================================');

		// Warmup
		for (_ in 0...20) {
			final s0 = Json.stringify(blubObj);
			final p0:BlubData = Json.parse(s0);
			#if tink_json
			final s1 = tink.Json.stringify(blubObj);
			final p1:BlubData = tink.Json.parse(s1);
			#end
			final s2 = haxe.Json.stringify(blubObj);
			final p2:Dynamic = haxe.Json.parse(s2);
		}

		// --- 1. PARSE BENCHMARK ---
		log('--- PARSE ---');

		final tKhmParse0 = haxe.Timer.stamp();
		var khmSum = 0.0;
		for (_ in 0...iterations) {
			final r:BlubData = Json.parse(jsonStr);
			khmSum += r.blub[0].foo[0].bar[0];
		}
		final khmParseTime = (haxe.Timer.stamp() - tKhmParse0) * 1000.0;

		#if tink_json
		final tTinkParse0 = haxe.Timer.stamp();
		var tinkSum = 0.0;
		for (_ in 0...iterations) {
			final r:BlubData = tink.Json.parse(jsonStr);
			tinkSum += r.blub[0].foo[0].bar[0];
		}
		final tinkParseTime = (haxe.Timer.stamp() - tTinkParse0) * 1000.0;
		#end

		final tRawParse0 = haxe.Timer.stamp();
		var rawSum = 0.0;
		for (_ in 0...iterations) {
			final r:Dynamic = haxe.Json.parse(jsonStr);
			final b:Array<Dynamic> = r.blub;
			final f:Array<Dynamic> = b[0].foo;
			final bar:Array<Dynamic> = f[0].bar;
			rawSum += (bar[0] : Float);
		}
		final rawParseTime = (haxe.Timer.stamp() - tRawParse0) * 1000.0;

		log(formatRow("khm.Json.parse", khmParseTime, iterations, khmParseTime));
		#if tink_json
		log(formatRow("tink.Json.parse", tinkParseTime, iterations, khmParseTime));
		#end
		log(formatRow("haxe.Json.parse (raw)", rawParseTime, iterations, khmParseTime));
		log('');

		// --- 2. STRINGIFY BENCHMARK ---
		log('--- STRINGIFY ---');

		final tKhmStr0 = haxe.Timer.stamp();
		var khmLen = 0;
		for (_ in 0...iterations) {
			final s = Json.stringify(blubObj);
			khmLen += s.length;
		}
		final khmStrTime = (haxe.Timer.stamp() - tKhmStr0) * 1000.0;

		#if tink_json
		final tTinkStr0 = haxe.Timer.stamp();
		var tinkLen = 0;
		for (_ in 0...iterations) {
			final s:String = tink.Json.stringify(blubObj);
			tinkLen += s.length;
		}
		final tinkStrTime = (haxe.Timer.stamp() - tTinkStr0) * 1000.0;
		#end

		final tRawStr0 = haxe.Timer.stamp();
		var rawLen = 0;
		for (_ in 0...iterations) {
			final s = haxe.Json.stringify(blubObj);
			rawLen += s.length;
		}
		final rawStrTime = (haxe.Timer.stamp() - tRawStr0) * 1000.0;

		log(formatRow("khm.Json.stringify", khmStrTime, iterations, khmStrTime));
		#if tink_json
		log(formatRow("tink.Json.stringify", tinkStrTime, iterations, khmStrTime));
		#end
		log(formatRow("haxe.Json.stringify (raw)", rawStrTime, iterations, khmStrTime));
		log('');
	}

	static function runGithubRepoBenchmark(iterations:Int) {
		final repoJson = '{\n' + '  "id": 54901281,\n' + '  "name": "tink_json",\n' +
			'  "full_name": "haxetink/tink_json",\n' + '  "owner": {\n' +
			'    "login": "haxetink",\n' + '    "id": 4798247,\n' +
			'    "avatar_url": "https://avatars.githubusercontent.com/u/4798247?v=3",\n' +
			'    "gravatar_id": "",\n' +
			'    "url": "https://api.github.com/users/haxetink",\n' +
			'    "html_url": "https://github.com/haxetink",\n' +
			'    "followers_url": "https://api.github.com/users/haxetink/followers",\n' +
			'    "following_url": "https://api.github.com/users/haxetink/following{/other_user}",\n' +
			'    "gists_url": "https://api.github.com/users/haxetink/gists{/gist_id}",\n' +
			'    "starred_url": "https://api.github.com/users/haxetink/starred{/owner}{/repo}",\n' +
			'    "subscriptions_url": "https://api.github.com/users/haxetink/subscriptions",\n' +
			'    "organizations_url": "https://api.github.com/users/haxetink/orgs",\n' +
			'    "repos_url": "https://api.github.com/users/haxetink/repos",\n' +
			'    "events_url": "https://api.github.com/users/haxetink/events{/privacy}",\n' +
			'    "received_events_url": "https://api.github.com/users/haxetink/received_events",\n' +
			'    "type": "Organization",\n' + '    "site_admin": false\n' + '  },\n' +
			'  "private": false,\n' +
			'  "html_url": "https://github.com/haxetink/tink_json",\n' +
			'  "description": "Macro powered JSON.",\n' + '  "fork": false,\n' +
			'  "url": "https://api.github.com/repos/haxetink/tink_json",\n' +
			'  "forks_url": "https://api.github.com/repos/haxetink/tink_json/forks",\n' +
			'  "keys_url": "https://api.github.com/repos/haxetink/tink_json/keys{/key_id}",\n' +
			'  "collaborators_url": "https://api.github.com/repos/haxetink/tink_json/collaborators{/collaborator}",\n' +
			'  "teams_url": "https://api.github.com/repos/haxetink/tink_json/teams",\n' +
			'  "hooks_url": "https://api.github.com/repos/haxetink/tink_json/hooks",\n' +
			'  "issue_events_url": "https://api.github.com/repos/haxetink/tink_json/issues/events{/number}",\n' +
			'  "events_url": "https://api.github.com/repos/haxetink/tink_json/events",\n' +
			'  "assignees_url": "https://api.github.com/repos/haxetink/tink_json/assignees{/user}",\n' +
			'  "branches_url": "https://api.github.com/repos/haxetink/tink_json/branches{/branch}",\n' +
			'  "tags_url": "https://api.github.com/repos/haxetink/tink_json/tags",\n' +
			'  "blobs_url": "https://api.github.com/repos/haxetink/tink_json/git/blobs{/sha}",\n' +
			'  "git_tags_url": "https://api.github.com/repos/haxetink/tink_json/git/tags{/sha}",\n' +
			'  "git_refs_url": "https://api.github.com/repos/haxetink/tink_json/git/refs{/sha}",\n' +
			'  "trees_url": "https://api.github.com/repos/haxetink/tink_json/git/trees{/sha}",\n' +
			'  "statuses_url": "https://api.github.com/repos/haxetink/tink_json/statuses/{sha}",\n' +
			'  "languages_url": "https://api.github.com/repos/haxetink/tink_json/languages",\n' +
			'  "stargazers_url": "https://api.github.com/repos/haxetink/tink_json/stargazers",\n' +
			'  "contributors_url": "https://api.github.com/repos/haxetink/tink_json/contributors",\n' +
			'  "subscribers_url": "https://api.github.com/repos/haxetink/tink_json/subscribers",\n' +
			'  "subscription_url": "https://api.github.com/repos/haxetink/tink_json/subscription",\n' +
			'  "commits_url": "https://api.github.com/repos/haxetink/tink_json/commits{/sha}",\n' +
			'  "git_commits_url": "https://api.github.com/repos/haxetink/tink_json/git/commits{/sha}",\n' +
			'  "comments_url": "https://api.github.com/repos/haxetink/tink_json/comments{/number}",\n' +
			'  "issue_comment_url": "https://api.github.com/repos/haxetink/tink_json/issues/comments{/number}",\n' +
			'  "contents_url": "https://api.github.com/repos/haxetink/tink_json/contents/{+path}",\n' +
			'  "compare_url": "https://api.github.com/repos/haxetink/tink_json/compare/{base}...{head}",\n' +
			'  "merges_url": "https://api.github.com/repos/haxetink/tink_json/merges",\n' +
			'  "archive_url": "https://api.github.com/repos/haxetink/tink_json/{archive_format}{/ref}",\n' +
			'  "downloads_url": "https://api.github.com/repos/haxetink/tink_json/downloads",\n' +
			'  "issues_url": "https://api.github.com/repos/haxetink/tink_json/issues{/number}",\n' +
			'  "pulls_url": "https://api.github.com/repos/haxetink/tink_json/pulls{/number}",\n' +
			'  "milestones_url": "https://api.github.com/repos/haxetink/tink_json/milestones{/number}",\n' +
			'  "notifications_url": "https://api.github.com/repos/haxetink/tink_json/notifications{?since,all,participating}",\n' +
			'  "labels_url": "https://api.github.com/repos/haxetink/tink_json/labels{/name}",\n' +
			'  "releases_url": "https://api.github.com/repos/haxetink/tink_json/releases{/id}",\n' +
			'  "deployments_url": "https://api.github.com/repos/haxetink/tink_json/deployments",\n' +
			'  "created_at": "2016-03-28T15:16:18Z",\n' +
			'  "updated_at": "2016-03-30T15:31:06Z",\n' +
			'  "pushed_at": "2016-04-04T07:49:33Z",\n' +
			'  "git_url": "git://github.com/haxetink/tink_json.git",\n' +
			'  "ssh_url": "git@github.com:haxetink/tink_json.git",\n' +
			'  "clone_url": "https://github.com/haxetink/tink_json.git",\n' +
			'  "svn_url": "https://github.com/haxetink/tink_json",\n' +
			'  "homepage": null,\n' + '  "size": 32,\n' + '  "stargazers_count": 1,\n' +
			'  "watchers_count": 1,\n' + '  "language": "Haxe",\n' +
			'  "has_issues": true,\n' + '  "has_downloads": true,\n' +
			'  "has_wiki": true,\n' + '  "has_pages": false,\n' + '  "forks_count": 0,\n' +
			'  "mirror_url": null,\n' + '  "open_issues_count": 1,\n' + '  "forks": 0,\n' +
			'  "open_issues": 1,\n' + '  "watchers": 1,\n' +
			'  "default_branch": "master",\n' + '  "organization": {\n' +
			'    "login": "haxetink",\n' + '    "id": 4798247,\n' +
			'    "avatar_url": "https://avatars.githubusercontent.com/u/4798247?v=3",\n' +
			'    "gravatar_id": "",\n' +
			'    "url": "https://api.github.com/users/haxetink",\n' +
			'    "html_url": "https://github.com/haxetink",\n' +
			'    "followers_url": "https://api.github.com/users/haxetink/followers",\n' +
			'    "following_url": "https://api.github.com/users/haxetink/following{/other_user}",\n' +
			'    "gists_url": "https://api.github.com/users/haxetink/gists{/gist_id}",\n' +
			'    "starred_url": "https://api.github.com/users/haxetink/starred{/owner}{/repo}",\n' +
			'    "subscriptions_url": "https://api.github.com/users/haxetink/subscriptions",\n' +
			'    "organizations_url": "https://api.github.com/users/haxetink/orgs",\n' +
			'    "repos_url": "https://api.github.com/users/haxetink/repos",\n' +
			'    "events_url": "https://api.github.com/users/haxetink/events{/privacy}",\n' +
			'    "received_events_url": "https://api.github.com/users/haxetink/received_events",\n' +
			'    "type": "Organization",\n' + '    "site_admin": false\n' + '  },\n' +
			'  "network_count": 0,\n' + '  "subscribers_count": 1\n' + '}';

		final parsedRepo:GithubRepo = Json.parse(repoJson);

		log('========================================================================');
		log('BENCHMARK: Tink GitHub Repo Example (Payload: ${repoJson.length} bytes, Iterations: $iterations)');
		log('========================================================================');

		// Warmup
		for (_ in 0...20) {
			final p0:GithubRepo = Json.parse(repoJson);
			final s0 = Json.stringify(p0);
			#if tink_json
			final p1:GithubRepo = tink.Json.parse(repoJson);
			final s1 = tink.Json.stringify(p1);
			#end
			final p2:Dynamic = haxe.Json.parse(repoJson);
			final s2 = haxe.Json.stringify(p2);
		}

		// --- 1. PARSE BENCHMARK ---
		log('--- PARSE ---');

		final tKhmParse0 = haxe.Timer.stamp();
		var khmCount = 0;
		for (_ in 0...iterations) {
			final r:GithubRepo = Json.parse(repoJson);
			khmCount += r.id + r.owner.id;
		}
		final khmParseTime = (haxe.Timer.stamp() - tKhmParse0) * 1000.0;

		#if tink_json
		final tTinkParse0 = haxe.Timer.stamp();
		var tinkCount = 0;
		for (_ in 0...iterations) {
			final r:GithubRepo = tink.Json.parse(repoJson);
			tinkCount += r.id + r.owner.id;
		}
		final tinkParseTime = (haxe.Timer.stamp() - tTinkParse0) * 1000.0;
		#end

		final tRawParse0 = haxe.Timer.stamp();
		var rawCount = 0;
		for (_ in 0...iterations) {
			final r:Dynamic = haxe.Json.parse(repoJson);
			rawCount += (r.id : Int) + (r.owner.id : Int);
		}
		final rawParseTime = (haxe.Timer.stamp() - tRawParse0) * 1000.0;

		log(formatRow("khm.Json.parse", khmParseTime, iterations, khmParseTime));
		#if tink_json
		log(formatRow("tink.Json.parse", tinkParseTime, iterations, khmParseTime));
		#end
		log(formatRow("haxe.Json.parse (raw)", rawParseTime, iterations, khmParseTime));
		log('');

		// --- 2. STRINGIFY BENCHMARK ---
		log('--- STRINGIFY ---');

		final tKhmStr0 = haxe.Timer.stamp();
		var khmLen = 0;
		for (_ in 0...iterations) {
			final s = Json.stringify(parsedRepo);
			khmLen += s.length;
		}
		final khmStrTime = (haxe.Timer.stamp() - tKhmStr0) * 1000.0;

		#if tink_json
		final tTinkStr0 = haxe.Timer.stamp();
		var tinkLen = 0;
		for (_ in 0...iterations) {
			final s:String = tink.Json.stringify(parsedRepo);
			tinkLen += s.length;
		}
		final tinkStrTime = (haxe.Timer.stamp() - tTinkStr0) * 1000.0;
		#end

		final tRawStr0 = haxe.Timer.stamp();
		var rawLen = 0;
		for (_ in 0...iterations) {
			final s = haxe.Json.stringify(parsedRepo);
			rawLen += s.length;
		}
		final rawStrTime = (haxe.Timer.stamp() - tRawStr0) * 1000.0;

		log(formatRow("khm.Json.stringify", khmStrTime, iterations, khmStrTime));
		#if tink_json
		log(formatRow("tink.Json.stringify", tinkStrTime, iterations, khmStrTime));
		#end
		log(formatRow("haxe.Json.stringify (raw)", rawStrTime, iterations, khmStrTime));
		log('');
	}

	public static function main() {
		runBlubBenchmark(10000);
		runGithubRepoBenchmark(5000);
	}
}
