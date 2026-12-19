// FIXME: if an exception is thrown, we shouldn't necessarily cache...
// FIXME: there's some annoying duplication of code in the various versioned mains

// add the Range header in there too. should return 206

// FIXME: cgi per-request arena allocator

// i need to add a bunch of type templates for validations... mayne @NotNull or NotNull!

// FIXME: I might make a cgi proxy class which can change things; the underlying one is still immutable
// but the later one can edit and simplify the api. You'd have to use the subclass tho!

/*
void foo(int f, @("test") string s) {}

void main() {
	static if(is(typeof(foo) Params == __parameters))
		//pragma(msg, __traits(getAttributes, Params[0]));
		pragma(msg, __traits(getAttributes, Params[1..2]));
	else
		pragma(msg, "fail");
}
*/

// Note: spawn-fcgi can help with fastcgi on nginx

// FIXME: to do: add openssl optionally
// make sure embedded_httpd doesn't send two answers if one writes() then dies

// future direction: websocket as a separate process that you can sendfile to for an async passoff of those long-lived connections

/*
	Session manager process: it spawns a new process, passing a
	command line argument, to just be a little key/value store
	of some serializable struct. On Windows, it CreateProcess.
	On Linux, it can just fork or maybe fork/exec. The session
	key is in a cookie.

	Server-side event process: spawns an async manager. You can
	push stuff out to channel ids and the clients listen to it.

	websocket process: spawns an async handler. They can talk to
	each other or get info from a cgi request.

	Tempting to put web.d 2.0 in here. It would:
		* map urls and form generation to functions
		* have data presentation magic
		* do the skeleton stuff like 1.0
		* auto-cache generated stuff in files (at least if pure?)
		* introspect functions in json for consumers


	https://linux.die.net/man/3/posix_spawn
*/

/++
	Provides a uniform server-side API for CGI, FastCGI, SCGI, and HTTP web applications. Offers both lower- and higher- level api options among other common (optional) things like websocket and event source serving support, session management, and job scheduling.

	---
	import arsd.cgi;

	// Instead of writing your own main(), you should write a function
	// that takes a Cgi param, and use mixin GenericMain
	// for maximum compatibility with different web servers.
	void hello(Cgi cgi) {
		cgi.setResponseContentType("text/plain");

		if("name" in cgi.get)
			cgi.write("Hello, " ~ cgi.get["name"]);
		else
			cgi.write("Hello, world!");
	}

	mixin GenericMain!hello;
	---

	Or:
	---
	import arsd.cgi;

	class MyApi : WebObject {
		@UrlName("")
		string hello(string name = null) {
			if(name is null)
				return "Hello, world!";
			else
				return "Hello, " ~ name;
		}
	}
	mixin DispatcherMain!(
		"/".serveApi!MyApi
	);
	---

	$(NOTE
		Please note that using the higher-level api will add a dependency on arsd.dom and arsd.jsvar to your application.
		If you use `dmd -i` or `ldc2 -i` to build, it will just work, but with dub, you will have do `dub add arsd-official:jsvar`
		and `dub add arsd-official:dom` yourself.
	)

	Test on console (works in any interface mode):
	$(CONSOLE
		$ ./cgi_hello GET / name=whatever
	)

	If using http version (default on `dub` builds, or on custom builds when passing `-version=embedded_httpd` to dmd):
	$(CONSOLE
		$ ./cgi_hello --port 8080
		# now you can go to http://localhost:8080/?name=whatever
	)

	Please note: the default port for http is 8085 and for scgi is 4000. I recommend you set your own by the command line argument in a startup script instead of relying on any hard coded defaults. It is possible though to code your own with [RequestServer], however.


	Build_Configurations:

	cgi.d tries to be flexible to meet your needs. It is possible to configure it both at runtime (by writing your own `main` function and constructing a [RequestServer] object) or at compile time using the `version` switch to the compiler or a dub `subConfiguration`.

	If you are using `dub`, use:

	```sdlang
	subConfiguration "arsd-official:cgi" "VALUE_HERE"
	```

	or to dub.json:

	```json
        	"subConfigurations": {"arsd-official:cgi": "VALUE_HERE"}
	```

	to change versions. The possible options for `VALUE_HERE` are:

	$(LIST
		* `embedded_httpd` for the embedded httpd version (built-in web server). This is the default for dub builds. You can run the program then connect directly to it from your browser. Note: prior to version 11, this would be embedded_httpd_processes on Linux and embedded_httpd_threads everywhere else. It now means embedded_httpd_hybrid everywhere supported and embedded_httpd_threads everywhere else.
		* `cgi` for traditional cgi binaries. These are run by an outside web server as-needed to handle requests.
		* `fastcgi` for FastCGI builds. FastCGI is managed from an outside helper, there's one built into Microsoft IIS, Apache httpd, and Lighttpd, and a generic program you can use with nginx called `spawn-fcgi`. If you don't already know how to use it, I suggest you use one of the other modes.
		* `scgi` for SCGI builds. SCGI is a simplified form of FastCGI, where you run the server as an application service which is proxied by your outside webserver. Please note: on nginx make sure you add `scgi_param  PATH_INFO          $document_uri;` to the config!
		* `stdio_http` for speaking raw http over stdin and stdout. This is made for systemd services. See [RequestServer.serveSingleHttpConnectionOnStdio] for more information.
	)

	With dmd, use:

	$(TABLE_ROWS

		* + Interfaces
		  + (mutually exclusive)

		* - `-version=plain_cgi`
			- The default building the module alone without dub - a traditional, plain CGI executable will be generated.
		* - `-version=embedded_httpd`
			- A HTTP server will be embedded in the generated executable. This is default when building with dub.
		* - `-version=fastcgi`
			- A FastCGI executable will be generated.
		* - `-version=scgi`
			- A SCGI (SimpleCGI) executable will be generated.
		* - `-version=embedded_httpd_hybrid`
			- A HTTP server that uses a combination of processes, threads, and fibers to better handle large numbers of idle connections. Recommended if you are going to serve websockets in a non-local application.
		* - `-version=embedded_httpd_threads`
			- The embedded HTTP server will use a single process with a thread pool. (use instead of plain `embedded_httpd` if you want this specific implementation)
		* - `-version=embedded_httpd_processes`
			- The embedded HTTP server will use a prefork style process pool. (use instead of plain `embedded_httpd` if you want this specific implementation)
		* - `-version=stdio_http`
			- The embedded HTTP server will be spoken over stdin and stdout.

		* + Tweaks
		  + (can be used together with others)

		* - `-version=with_openssl`
			- not currently used
		* - `-version=cgi_embedded_sessions`
			- The session server will be embedded in the cgi.d server process
		* - `-version=cgi_session_server_process`
			- The session will be provided in a separate process, provided by cgi.d.
	)

	For example,

	For CGI, `dmd yourfile.d cgi.d` then put the executable in your cgi-bin directory. You should check your server's configuration for security as described here https://httpoxy.org/ if you also do client http requests.

	For FastCGI: `dmd yourfile.d cgi.d -version=fastcgi` and run it. spawn-fcgi helps on nginx. You can put the file in the directory for Apache. On IIS, run it with a port on the command line (this causes it to call FCGX_OpenSocket, which can work on nginx too).

	For SCGI: `dmd yourfile.d cgi.d -version=scgi` and run the executable, providing a port number on the command line.

	For an embedded HTTP server, run `dmd yourfile.d cgi.d -version=embedded_httpd` and run the generated program. It listens on port 8085 by default. You can change this on the command line with the --port option when running your program.

	Command_line_interface:

	If using [GenericMain] or [DispatcherMain], an application using arsd.cgi will offer a command line interface out of the box.

	See [RequestServer.listenSpec] for more information.

	Simulating_requests:

	If you are using one of the [GenericMain] or [DispatcherMain] mixins, or main with your own call to [RequestServer.trySimulatedRequest], you can simulate requests from your command-ine shell. Call the program like this:

	$(CONSOLE
	./yourprogram GET / name=adr
	)

	And it will print the result to stdout instead of running a server, regardless of build more..

	CGI_Setup_tips:

	On Apache, you may do `SetHandler cgi-script` in your `.htaccess` file to set a particular file to be run through the cgi program. Note that all "subdirectories" of it also run the program; if you configure `/foo` to be a cgi script, then going to `/foo/bar` will call your cgi handler function with `cgi.pathInfo == "/bar"`.

	Overview_Of_Basic_Concepts:

	cgi.d offers both lower-level handler apis as well as higher-level auto-dispatcher apis. For a lower-level handler function, you'll probably want to review the following functions:

		Input: [Cgi.get], [Cgi.post], [Cgi.request], [Cgi.files], [Cgi.cookies], [Cgi.pathInfo], [Cgi.requestMethod],
		       and HTTP headers ([Cgi.headers], [Cgi.userAgent], [Cgi.referrer], [Cgi.accept], [Cgi.authorization], [Cgi.lastEventId])

		Output: [Cgi.write], [Cgi.header], [Cgi.setResponseStatus], [Cgi.setResponseContentType], [Cgi.gzipResponse]

		Cookies: [Cgi.setCookie], [Cgi.clearCookie], [Cgi.cookie], [Cgi.cookies]

		Caching: [Cgi.setResponseExpires], [Cgi.updateResponseExpires], [Cgi.setCache]

		Redirections: [Cgi.setResponseLocation]

		Other Information: [Cgi.remoteAddress], [Cgi.https], [Cgi.port], [Cgi.scriptName], [Cgi.requestUri], [Cgi.getCurrentCompleteUri], [Cgi.onRequestBodyDataReceived]

		Websockets: [Websocket], [websocketRequested], [acceptWebsocket]. For websockets, use the `embedded_httpd_hybrid` build mode for best results, because it is optimized for handling large numbers of idle connections compared to the other build modes.

		Overriding behavior for special cases streaming input data: see the virtual functions [Cgi.handleIncomingDataChunk], [Cgi.prepareForIncomingDataChunks], [Cgi.cleanUpPostDataState]

	A basic program using the lower-level api might look like:

		---
		import arsd.cgi;

		// you write a request handler which always takes a Cgi object
		void handler(Cgi cgi) {
			/+
				when the user goes to your site, suppose you are being hosted at http://example.com/yourapp

				If the user goes to http://example.com/yourapp/test?name=value
				then the url will be parsed out into the following pieces:

					cgi.pathInfo == "/test". This is everything after yourapp's name. (If you are doing an embedded http server, your app's name is blank, so pathInfo will be the whole path of the url.)

					cgi.scriptName == "yourapp". With an embedded http server, this will be blank.

					cgi.host == "example.com"

					cgi.https == false

					cgi.queryString == "name=value" (there's also cgi.search, which will be "?name=value", including the ?)

					The query string is further parsed into the `get` and `getArray` members, so:

					cgi.get == ["name": "value"], meaning you can do `cgi.get["name"] == "value"`

					And

					cgi.getArray == ["name": ["value"]].

					Why is there both `get` and `getArray`? The standard allows names to be repeated. This can be very useful,
					it is how http forms naturally pass multiple items like a set of checkboxes. So `getArray` is the complete data
					if you need it. But since so often you only care about one value, the `get` member provides more convenient access.

				We can use these members to process the request and build link urls. Other info from the request are in other members, we'll look at them later.
			+/
			switch(cgi.pathInfo) {
				// the home page will be a small html form that can set a cookie.
				case "/":
					cgi.write(`<!DOCTYPE html>
					<html>
					<body>
						<form method="POST" action="set-cookie">
							<label>Your name: <input type="text" name="name" /></label>
							<input type="submit" value="Submit" />
						</form>
					</body>
					</html>
					`, true); // the , true tells it that this is the one, complete response i want to send, allowing some optimizations.
				break;
				// POSTing to this will set a cookie with our submitted name
				case "/set-cookie":
					// HTTP has a number of request methods (also called "verbs") to tell
					// what you should do with the given resource.
					// The most common are GET and POST, the ones used in html forms.
					// You can check which one was used with the `cgi.requestMethod` property.
					if(cgi.requestMethod == Cgi.RequestMethod.POST) {

						// headers like redirections need to be set before we call `write`
						cgi.setResponseLocation("read-cookie");

						// just like how url params go into cgi.get/getArray, form data submitted in a POST
						// body go to cgi.post/postArray. Please note that a POST request can also have get
						// params in addition to post params.
						//
						// There's also a convenience function `cgi.request("name")` which checks post first,
						// then get if it isn't found there, and then returns a default value if it is in neither.
						if("name" in cgi.post) {
							// we can set cookies with a method too
							// again, cookies need to be set before calling `cgi.write`, since they
							// are a kind of header.
							cgi.setCookie("name" , cgi.post["name"]);
						}

						// the user will probably never see this, since the response location
						// is an automatic redirect, but it is still best to say something anyway
						cgi.write("Redirecting you to see the cookie...", true);
					} else {
						// you can write out response codes and headers
						// as well as response bodies
						//
						// But always check the cgi docs before using the generic
						// `header` method - if there is a specific method for your
						// header, use it before resorting to the generic one to avoid
						// a header value from being sent twice.
						cgi.setResponseLocation("405 Method Not Allowed");
						// there is no special accept member, so you can use the generic header function
						cgi.header("Accept: POST");
						// but content type does have a method, so prefer to use it:
						cgi.setResponseContentType("text/plain");

						// all the headers are buffered, and will be sent upon the first body
						// write. you can actually modify some of them before sending if need be.
						cgi.write("You must use the POST http verb on this resource.", true);
					}
				break;
				// and GETting this will read the cookie back out
				case "/read-cookie":
					// I did NOT pass `,true` here because this is writing a partial response.
					// It is possible to stream data to the user in chunks by writing partial
					// responses the calling `cgi.flush();` to send the partial response immediately.
					// normally, you'd only send partial chunks if you have to - it is better to build
					// a response as a whole and send it as a whole whenever possible - but here I want
					// to demo that you can.
					cgi.write("Hello, ");
					if("name" in cgi.cookies) {
						import arsd.dom; // dom.d provides a lot of helpers for html
						// since the cookie is set, we need to write it out properly to
						// avoid cross-site scripting attacks.
						//
						// Getting this stuff right automatically is a benefit of using the higher
						// level apis, but this demo is to show the fundamental building blocks, so
						// we're responsible to take care of it.
						cgi.write(htmlEntitiesEncode(cgi.cookies["name"]));
					} else {
						cgi.write("friend");
					}

					// note that I never called cgi.setResponseContentType, since the default is text/html.
					// it doesn't hurt to do it explicitly though, just remember to do it before any cgi.write
					// calls.
				break;
				default:
					// no path matched
					cgi.setResponseStatus("404 Not Found");
					cgi.write("Resource not found.", true);
			}
		}

		// and this adds the boilerplate to set up a server according to the
		// compile version configuration and call your handler as requests come in
		mixin GenericMain!handler; // the `handler` here is the name of your function
		---

	Even if you plan to always use the higher-level apis, I still recommend you at least familiarize yourself with the lower level functions, since they provide the lightest weight, most flexible options to get down to business if you ever need them.

	In the lower-level api, the [Cgi] object represents your HTTP transaction. It has functions to describe the request and for you to send your response. It leaves the details of how you o it up to you. The general guideline though is to avoid depending any variables outside your handler function, since there's no guarantee they will survive to another handler. You can use global vars as a lazy initialized cache, but you should always be ready in case it is empty. (One exception: if you use `-version=embedded_httpd_threads -version=cgi_no_fork`, then you can rely on it more, but you should still really write things assuming your function won't have anything survive beyond its return for max scalability and compatibility.)

	A basic program using the higher-level apis might look like:

		---
		/+
		import arsd.cgi;

		struct LoginData {
			string currentUser;
		}

		class AppClass : WebObject {
			string foo() {}
		}

		mixin DispatcherMain!(
			"/assets/.serveStaticFileDirectory("assets/", true), // serve the files in the assets subdirectory
			"/".serveApi!AppClass,
			"/thing/".serveRestObject,
		);
		+/
		---

	Guide_for_PHP_users:
		(Please note: I wrote this section in 2008. A lot of PHP hosts still ran 4.x back then, so it was common to avoid using classes - introduced in php 5 - to maintain compatibility! If you're coming from php more recently, this may not be relevant anymore, but still might help you.)

		If you are coming from old-style PHP, here's a quick guide to help you get started:

		$(SIDE_BY_SIDE
			$(COLUMN
				```php
				<?php
					$foo = $_POST["foo"];
					$bar = $_GET["bar"];
					$baz = $_COOKIE["baz"];

					$user_ip = $_SERVER["REMOTE_ADDR"];
					$host = $_SERVER["HTTP_HOST"];
					$path = $_SERVER["PATH_INFO"];

					setcookie("baz", "some value");

					echo "hello!";
				?>
				```
			)
			$(COLUMN
				---
				import arsd.cgi;
				void app(Cgi cgi) {
					string foo = cgi.post["foo"];
					string bar = cgi.get["bar"];
					string baz = cgi.cookies["baz"];

					string user_ip = cgi.remoteAddress;
					string host = cgi.host;
					string path = cgi.pathInfo;

					cgi.setCookie("baz", "some value");

					cgi.write("hello!");
				}

				mixin GenericMain!app
				---
			)
		)

		$(H3 Array elements)


		In PHP, you can give a form element a name like `"something[]"`, and then
		`$_POST["something"]` gives an array. In D, you can use whatever name
		you want, and access an array of values with the `cgi.getArray["name"]` and
		`cgi.postArray["name"]` members.

		$(H3 Databases)

		PHP has a lot of stuff in its standard library. cgi.d doesn't include most
		of these, but the rest of my arsd repository has much of it. For example,
		to access a MySQL database, download `database.d` and `mysql.d` from my
		github repo, and try this code (assuming, of course, your database is
		set up):

		---
		import arsd.cgi;
		import arsd.mysql;

		void app(Cgi cgi) {
			auto database = new MySql("localhost", "username", "password", "database_name");
			foreach(row; mysql.query("SELECT count(id) FROM people"))
				cgi.write(row[0] ~ " people in database");
		}

		mixin GenericMain!app;
		---

		Similar modules are available for PostgreSQL, Microsoft SQL Server, and SQLite databases,
		implementing the same basic interface.

	See_Also:

	You may also want to see [arsd.dom], [arsd.webtemplate], and maybe some functions from my old [arsd.html] for more code for making
	web applications. dom and webtemplate are used by the higher-level api here in cgi.d.

	For working with json, try [arsd.jsvar].

	[arsd.database], [arsd.mysql], [arsd.postgres], [arsd.mssql], and [arsd.sqlite] can help in
	accessing databases.

	If you are looking to access a web application via HTTP, try [arsd.http2].

	Copyright:

	cgi.d copyright 2008-2026, Adam D. Ruppe. Provided under the Boost Software License.

	History:
		An import of `arsd.core` was added on March 21, 2023 (dub v11.0). Prior to this, the module's default configuration was completely stand-alone. You must now include the `core.d` file in your builds with `cgi.d`.

		This change is primarily to integrate the event loops across the library, allowing you to more easily use cgi.d along with my other libraries like simpledisplay and http2.d. Previously, you'd have to run separate helper threads. Now, they can all automatically work together.

		The `struct Uri` was removed on November 2, 2025. You can find that now in [arsd.http2]. Other functions, including `rawurlencode`, `makeDataUrl`, `decodeVariablesSingle`, and `encodeVariables` were moved to [arsd.uri].

		Prior to September 20, 2026, the server defaulted for forking at least once on compatible platforms. It was set to default false on that date, and support for it was removed fully on November 8, 2026.

		Additionally, on September 20, 2026, all builds default to including the fiber hybrid if supported on the platform. As of November 8, 2026, the hybrid server is now integrated with [arsd.core] and its use is no longer optional.

		On October 9, 2026, the default format of responses using the [DispatcherMain], etc., changed to check the Accept header and some other heuristics. It generally assumes json unless html is requested. The way to request a format changed from `format=...` to `__format=...`.

		On December 3, 2026, the dispatcher will output `204 No Content` when you return `void` unless you write something else to the cgi object before returning, and OPTIONS request handling changed.

		Note: I'm actually trying to phase out the different build modes by default, in favor of using command line switches and/or function calls at runtime. I'll probably never *fully* remove them, but I'm moving toward compile switches disabling runtime detection and/or setting defaults instead of actually changing the build.
+/
module arsd.cgi;

// FIXME: Nullable!T can be a checkbox that enables/disables the T on the automatic form
// and a SumType!(T, R) can be a radio box to pick between T and R to disclose the extra boxes on the automatic form

/++
	This micro-example uses the [dispatcher] api to act as a simple http file server, serving files found in the current directory and its children.
+/
version(Demo)
unittest {
	import arsd.cgi;

	mixin DispatcherMain!(
		"/".serveStaticFileDirectory(null, true)
	);
}

/++
	Same as the previous example, but written out long-form without the use of [DispatcherMain] nor [GenericMain].
+/
version(Demo)
unittest {
	import arsd.cgi;

	void requestHandler(Cgi cgi) {
		cgi.dispatcher!(
			"/".serveStaticFileDirectory(null, true)
		);
	}

	// mixin GenericMain!requestHandler would add this function:
	void main(string[] args) {
		// this is all the content of [cgiMainImpl] which you can also call

		// cgi.d embeds a few add on functions like real time event forwarders
		// and session servers it can run in other processes. this spawns them, if needed.
		if(tryAddonServers(args))
			return;

		// cgi.d allows you to easily simulate http requests from the command line,
		// without actually starting a server. this function will do that.
		if(trySimulatedRequest!(requestHandler, Cgi)(args))
			return;

		RequestServer server;
		// you can change the default port here if you like
		// server.listeningPort = 9000;

		// then call this to let the command line args override your default
		server.configureFromCommandLine(args);

		// here is where you could print out the listeningPort to the user if you wanted

		// and serve the request(s) according to the compile configuration
		server.serve!(requestHandler)();

		// or you could explicitly choose a serve mode like this:
		// server.serveEmbeddedHttp!requestHandler();
	}
}

/++
	 cgi.d has built-in testing helpers too. These will provide mock requests and mock sessions that
	 otherwise run through the rest of the internal mechanisms to call your functions without actually
	 spinning up a server.
+/
version(Demo)
unittest {
	import arsd.cgi;

	void requestHandler(Cgi cgi) {

	}

	// D doesn't let me embed a unittest inside an example unittest
	// so this is a function, but you can do it however in your real program
	/* unittest */ void runTests() {
		auto tester = new CgiTester(&requestHandler);

		auto response = tester.GET("/");
		assert(response.code == 200);
	}
}

/++
	The session system works via a built-in spawnable server.

	Bugs:
		Requires addon servers, which are not implemented yet on Windows.
+/
version(Posix)
version(Demo)
unittest {
	import arsd.cgi;

	struct SessionData {
		string userId;
	}

	void handler(Cgi cgi) {
		auto session = cgi.getSessionObject!SessionData;

		if(cgi.pathInfo == "/login") {
			session.userId = cgi.queryString;
			cgi.setResponseLocation("view");
		} else {
			cgi.write(session.userId);
		}
	}

	mixin GenericMain!handler;
}

static import std.file;

static import arsd.core;
import arsd.core : EnableSynchronization; // polyfill for opend with removed monitor

version(Posix)
import arsd.core : makeNonBlocking;

import arsd.core : encodeUriComponent, decodeUriComponent;

version(Posix) {
	version(CRuntime_Musl) {

	} else version(minimal) {

	} else {
		version(FreeBSD) {
			// not implemented on bsds
		} else version(OpenBSD) {
			// I never implemented the fancy stuff there either
		} else {
			version=with_addon_servers;
		}
	}
}

// FIXME: can use the arsd.core function now but it is trivial anyway tbh
void cloexec(int fd) {
	version(Posix) {
		import core.sys.posix.fcntl;
		fcntl(fd, F_SETFD, FD_CLOEXEC);
	}
}

void cloexec(Socket s) {
	version(Posix) {
		import core.sys.posix.fcntl;
		fcntl(s.handle, F_SETFD, FD_CLOEXEC);
	}
}

// the servers must know about the connections to talk to them; the interfaces are vital
version(with_addon_servers)
	version=with_addon_servers_connections;


version(cgi_no_fiber) {
	static assert(0, "Support for non-fiber builds was dropped with arsd 13.0 (November 2026).");
}

version(embedded_httpd) {
	version=embedded_httpd_threads;
}

version(embedded_httpd_hybrid) {
	version=embedded_httpd_threads;
}

version(embedded_httpd_threads) {
	//  unless the user overrides the default..
	version(cgi_session_server_process)
		{}
	else
		version=cgi_embedded_sessions;
}
version(scgi) {
	//  unless the user overrides the default..
	version(cgi_session_server_process)
		{}
	else
		version=cgi_embedded_sessions;
}

// fall back if the other is not defined so we can cleanly version it below
version(cgi_embedded_sessions) {}
else version=cgi_session_server_process;


enum long defaultMaxContentLength = 5_000_000;

/*

	To do a file download offer in the browser:

    cgi.setResponseContentType("text/csv");
    cgi.header("Content-Disposition: attachment; filename=\"customers.csv\"");
*/

// FIXME: the location header is supposed to be an absolute url I guess.

// FIXME: would be cool to flush part of a dom document before complete
// somehow in here and dom.d.


// these are public so you can mixin GenericMain.
// FIXME: use a function level import instead!
public import std.string;
public import std.stdio;
public import std.conv;
import std.uni;
import std.algorithm.comparison;
import std.algorithm.searching;
import std.exception;
import std.base64;
static import std.algorithm;
import std.datetime;
import std.range;

import std.process;

import std.zlib;


T[] consume(T)(T[] range, int count) {
	if(count > range.length)
		count = range.length;
	return range[count..$];
}

int locationOf(T)(T[] data, string item) {
	const(ubyte[]) d = cast(const(ubyte[])) data;
	const(ubyte[]) i = cast(const(ubyte[])) item;

	// this is a vague sanity check to ensure we aren't getting insanely
	// sized input that will infinite loop below. it should never happen;
	// even huge file uploads ought to come in smaller individual pieces.
	if(d.length > (int.max/2))
		throw new Exception("excessive block of input");

	for(int a = 0; a < d.length; a++) {
		if(a + i.length > d.length)
			return -1;
		if(d[a..a+i.length] == i)
			return a;
	}

	return -1;
}

/// If you are doing a custom cgi class, mixing this in can take care of
/// the required constructors for you
mixin template ForwardCgiConstructors() {
	this(long maxContentLength = defaultMaxContentLength,
		string[string] env = null,
		const(ubyte)[] delegate() readdata = null,
		void delegate(const(ubyte)[]) _rawDataOutput = null,
		void delegate() _flush = null
		) { super(maxContentLength, env, readdata, _rawDataOutput, _flush); }

	this(string[] args) { super(args); }

	this(
		BufferedInputRange inputData,
		string address, ushort _port,
		int pathInfoStarts = 0,
		bool _https = false,
		void delegate(const(ubyte)[]) _rawDataOutput = null,
		void delegate() _flush = null,
		// this pointer tells if the connection is supposed to be closed after we handle this
		bool* closeConnection = null)
	{
		super(inputData, address, _port, pathInfoStarts, _https, _rawDataOutput, _flush, closeConnection);
	}

	this(BufferedInputRange ir, bool* closeConnection) { super(ir, closeConnection); }
}

/// thrown when a connection is closed remotely while we waiting on data from it
class ConnectionClosedException : Exception {
	this(string message, string file = __FILE__, size_t line = __LINE__, Throwable next = null) {
		super(message, file, line, next);
	}
}


version(Windows) {
// FIXME: ugly hack to solve stdin exception problems on Windows:
// reading stdin results in StdioException (Bad file descriptor)
// this is probably due to http://d.puremagic.com/issues/show_bug.cgi?id=3425
private struct stdin {
	struct ByChunk { // Replicates std.stdio.ByChunk
	private:
		ubyte[] chunk_;
	public:
		this(size_t size)
		in {
			assert(size, "size must be larger than 0");
		}
		do {
			chunk_ = new ubyte[](size);
			popFront();
		}

		@property bool empty() const {
			return !std.stdio.stdin.isOpen || std.stdio.stdin.eof; // Ugly, but seems to do the job
		}
		@property nothrow ubyte[] front() {	return chunk_; }
		void popFront()	{
			enforce(!empty, "Cannot call popFront on empty range");
			chunk_ = stdin.rawRead(chunk_);
		}
	}

	import core.sys.windows.windows;
static:

	T[] rawRead(T)(T[] buf) {
		uint bytesRead;
		auto result = ReadFile(GetStdHandle(STD_INPUT_HANDLE), buf.ptr, cast(int) (buf.length * T.sizeof), &bytesRead, null);

		if (!result) {
			auto err = GetLastError();
			if (err == 38/*ERROR_HANDLE_EOF*/ || err == 109/*ERROR_BROKEN_PIPE*/) // 'good' errors meaning end of input
				return buf[0..0];
			// Some other error, throw it

			char* buffer;
			scope(exit) LocalFree(buffer);

			// FORMAT_MESSAGE_ALLOCATE_BUFFER	= 0x00000100
			// FORMAT_MESSAGE_FROM_SYSTEM		= 0x00001000
			FormatMessageA(0x1100, null, err, 0, cast(char*)&buffer, 256, null);
			throw new Exception(to!string(buffer));
		}
		enforce(!(bytesRead % T.sizeof), "I/O error");
		return buf[0..bytesRead / T.sizeof];
	}

	auto byChunk(size_t sz) { return ByChunk(sz); }

	void close() {
		std.stdio.stdin.close;
	}
}
}

/// The main interface with the web request
class Cgi {
  public:
	/// the methods a request can be
	enum RequestMethod {
		GET, HEAD, POST, PUT, DELETE,
		OPTIONS, TRACE, CONNECT,
		PATCH, MERGE,
		QUERY, // https://www.rfc-editor.org/info/rfc10008/
		// this is an extension for when the method is not specified and you want to assume
		CommandLine }


	/+

	ubyte[] perRequestMemoryPool;
	void[] perRequestMemoryPoolWithPointers;
	// might want to just slice the buffer itself too when we happened to have gotten a full request inside it and don't need to decode
	// then the buffer also can be recycled if it is set.

	// we might also be able to set memory recyclable true by default, but then the property getters set it to false. but not all the things are property getters. but realistically anything except benchmarks are gonna get something lol so meh.

	/+
	struct VariableCollection {
		string[] opIndex(string name) {

		}
	}

	/++
		Call this to indicate that you've not retained any reference to the request-local memory (including all strings returned from the Cgi object) outside the request (you can .idup anything you need to store) and it is thus free to be freed or reused by another request.

		Most handlers should be able to call this; retaining memory is the exception in any cgi program, but since I can't prove it from inside the library, it plays it safe and lets the GC manage it unless you opt into this behavior. All cgi.d functions will duplicate strings if needed (e.g. session ids from cookies) so unless you're doing something yourself, this should be ok.

		History:
			Added
	+/
	public void recycleMemory() {

	}
	+/


	/++
		Cgi provides a per-request memory pool

	+/
	void[] allocateMemory(size_t nBytes) {

	}

	/// ditto
	void[] reallocateMemory(void[] old, size_t nBytes) {

	}

	/// ditto
	void freeMemory(void[] memory) {

	}
	+/


/*
	import core.runtime;
	auto args = Runtime.args();

	we can call the app a few ways:

	1) set up the environment variables and call the app (manually simulating CGI)
	2) simulate a call automatically:
		./app method 'uri'

		for example:
			./app get /path?arg arg2=something

	  Anything on the uri is treated as query string etc

	  on get method, further args are appended to the query string (encoded automatically)
	  on post method, further args are done as post


	  @name means import from file "name". if name == -, it uses stdin
	  (so info=@- means set info to the value of stdin)


	  Other arguments include:
	  	--cookie name=value (these are all concated together)
		--header 'X-Something: cool'
		--referrer 'something'
		--port 80
		--remote-address some.ip.address.here
		--https yes
		--user-agent 'something'
		--userpass 'user:pass'
		--authorization 'Basic base64encoded_user:pass'
		--accept 'content' // FIXME: better example
		--last-event-id 'something'
		--host 'something.com'
		--session name=value (these are added to a mock session, changes to the session are printed out as dummy response headers)

	  Non-simulation arguments:
	  	--port xxx listening port for non-cgi things (valid for the cgi interfaces)
		--listening-host  the ip address the application should listen on, or if you want to use unix domain sockets, it is here you can set them: `--listening-host unix:filename` or, on Linux, `--listening-host abstract:name`.

*/

	/** Initializes it with command line arguments (for easy testing) */
	this(string[] args, void delegate(const(ubyte)[]) _rawDataOutput = null) {
		rawDataOutput = _rawDataOutput;
		// these are all set locally so the loop works
		// without triggering errors in dmd 2.064
		// we go ahead and set them at the end of it to the this version
		int port;
		string referrer;
		string remoteAddress;
		string userAgent;
		string authorization;
		string origin;
		string accept;
		string lastEventId;
		bool https;
		string host;
		RequestMethod requestMethod;
		string requestUri;
		string pathInfo;
		string queryString;

		bool lookingForMethod;
		bool lookingForUri;
		string nextArgIs;

		string _cookie;
		string _queryString;
		string[][string] _post;
		string[string] _headers;

		string[] breakUp(string s) {
			string k, v;
			auto idx = s.indexOf("=");
			if(idx == -1) {
				k = s;
			} else {
				k = s[0 .. idx];
				v = s[idx + 1 .. $];
			}

			return [k, v];
		}

		lookingForMethod = true;

		scriptName = args[0];
		scriptFileName = args[0];

		environmentVariables = cast(const) environment.toAA;

		foreach(arg; args[1 .. $]) {
			if(arg.startsWith("--")) {
				nextArgIs = arg[2 .. $];
			} else if(nextArgIs.length) {
				if (nextArgIs == "cookie") {
					auto info = breakUp(arg);
					if(_cookie.length)
						_cookie ~= "; ";
					_cookie ~= encodeUriComponent(info[0]) ~ "=" ~ encodeUriComponent(info[1]);
				}
				if (nextArgIs == "session") {
					auto info = breakUp(arg);
					_commandLineSession[info[0]] = info[1];
				}

				else if (nextArgIs == "port") {
					port = to!int(arg);
				}
				else if (nextArgIs == "referrer") {
					referrer = arg;
				}
				else if (nextArgIs == "remote-address") {
					remoteAddress = arg;
				}
				else if (nextArgIs == "user-agent") {
					userAgent = arg;
				}
				else if (nextArgIs == "authorization") {
					authorization = arg;
				}
				else if (nextArgIs == "userpass") {
					authorization = "Basic " ~ Base64.encode(cast(immutable(ubyte)[]) (arg)).idup;
				}
				else if (nextArgIs == "origin") {
					origin = arg;
				}
				else if (nextArgIs == "accept") {
					accept = arg;
				}
				else if (nextArgIs == "last-event-id") {
					lastEventId = arg;
				}
				else if (nextArgIs == "https") {
					if(arg == "yes")
						https = true;
				}
				else if (nextArgIs == "header") {
					string thing, other;
					auto idx = arg.indexOf(":");
					if(idx == -1)
						throw new Exception("need a colon in a http header");
					thing = arg[0 .. idx];
					other = arg[idx + 1.. $];
					_headers[thing.strip.toLower()] = other.strip;
				}
				else if (nextArgIs == "host") {
					host = arg;
				}
				// else
				// skip, we don't know it but that's ok, it might be used elsewhere so no error

				nextArgIs = null;
			} else if(lookingForMethod) {
				lookingForMethod = false;
				lookingForUri = true;

				if(arg.asLowerCase().equal("commandline"))
					requestMethod = RequestMethod.CommandLine;
				else
					requestMethod = to!RequestMethod(arg.toUpper());
			} else if(lookingForUri) {
				lookingForUri = false;

				requestUri = arg;

				auto idx = arg.indexOf("?");
				if(idx == -1)
					pathInfo = arg;
				else {
					pathInfo = arg[0 .. idx];
					_queryString = arg[idx + 1 .. $];
				}
			} else {
				// it is an argument of some sort
				if(
					requestMethod == Cgi.RequestMethod.POST ||
					requestMethod == Cgi.RequestMethod.PATCH ||
					requestMethod == Cgi.RequestMethod.PUT ||
					requestMethod == Cgi.RequestMethod.QUERY ||
					requestMethod == Cgi.RequestMethod.CommandLine)
				{
					auto parts = breakUp(arg);
					_post[parts[0]] ~= parts[1];
					allPostNamesInOrder ~= parts[0];
					allPostValuesInOrder ~= parts[1];
				} else {
					if(_queryString.length)
						_queryString ~= "&";
					auto parts = breakUp(arg);
					_queryString ~= encodeUriComponent(parts[0]) ~ "=" ~ encodeUriComponent(parts[1]);
				}
			}
		}

		acceptsGzip = false;
		keepAliveRequested = false;
		requestHeaders = cast(immutable) _headers;

		cookie = _cookie;
		cookiesArray =  getCookieArray();
		cookies = keepLastOf(cookiesArray);

		queryString = _queryString;
		getArray = cast(immutable) decodeVariables(queryString, "&", &allGetNamesInOrder, &allGetValuesInOrder);
		get = keepLastOf(getArray);

		postArray = cast(immutable) _post;
		post = keepLastOf(_post);

		// FIXME
		filesArray = null;
		files = null;

		isCalledWithCommandLineArguments = true;

		this.port = port;
		this.referrer = referrer;
		this.remoteAddress = remoteAddress;
		this.userAgent = userAgent;
		this.authorization = authorization;
		this.origin = origin;
		this.accept = accept;
		this.lastEventId = lastEventId;
		this.https = https;
		this.host = host;
		this.requestMethod = requestMethod;
		this.requestUri = requestUri;
		this.pathInfo = pathInfo;
		this.queryString = queryString;
		this.postBody = null;
		this.requestContentType = null;
	}

	private {
		string[] allPostNamesInOrder;
		string[] allPostValuesInOrder;
		string[] allGetNamesInOrder;
		string[] allGetValuesInOrder;
	}

	CgiConnectionHandle getOutputFileHandle() {
		return _outputFileHandle;
	}

	CgiConnectionHandle _outputFileHandle = INVALID_CGI_CONNECTION_HANDLE;

	/** Initializes it using a CGI or CGI-like interface */
	this(long maxContentLength = defaultMaxContentLength,
		// use this to override the environment variable listing
		in string[string] env = null,
		// and this should return a chunk of data. return empty when done
		const(ubyte)[] delegate() readdata = null,
		// finally, use this to do custom output if needed
		void delegate(const(ubyte)[]) _rawDataOutput = null,
		// to flush teh custom output
		void delegate() _flush = null
		)
	{

		// these are all set locally so the loop works
		// without triggering errors in dmd 2.064
		// we go ahead and set them at the end of it to the this version
		int port;
		string referrer;
		string remoteAddress;
		string userAgent;
		string authorization;
		string origin;
		string accept;
		string lastEventId;
		bool https;
		string host;
		RequestMethod requestMethod;
		string requestUri;
		string pathInfo;
		string queryString;



		isCalledWithCommandLineArguments = false;
		rawDataOutput = _rawDataOutput;
		flushDelegate = _flush;
		auto getenv = delegate string(string var) {
			if(env is null)
				return std.process.environment.get(var);
			auto e = var in env;
			if(e is null)
				return null;
			return *e;
		};

		environmentVariables = env is null ?
			cast(const) environment.toAA :
			env;

		// fetching all the request headers
		string[string] requestHeadersHere;
		foreach(k, v; env is null ? cast(const) environment.toAA() : env) {
			if(k.startsWith("HTTP_")) {
				requestHeadersHere[replace(k["HTTP_".length .. $].toLower(), "_", "-")] = v;
			}
		}

		this.requestHeaders = assumeUnique(requestHeadersHere);

		requestUri = getenv("REQUEST_URI");

		cookie = getenv("HTTP_COOKIE");
		cookiesArray = getCookieArray();
		cookies = keepLastOf(cookiesArray);

		referrer = getenv("HTTP_REFERER");
		userAgent = getenv("HTTP_USER_AGENT");
		remoteAddress = getenv("REMOTE_ADDR");
		host = getenv("HTTP_HOST");
		pathInfo = getenv("PATH_INFO");

		queryString = getenv("QUERY_STRING");
		scriptName = getenv("SCRIPT_NAME");
		{
			import core.runtime;
			auto sfn = getenv("SCRIPT_FILENAME");
			scriptFileName = sfn.length ? sfn : (Runtime.args.length ? Runtime.args[0] : null);
		}

		bool iis = false;

		// Because IIS doesn't pass requestUri, we simulate it here if it's empty.
		if(requestUri.length == 0) {
			// IIS sometimes includes the script name as part of the path info - we don't want that
			if(pathInfo.length >= scriptName.length && (pathInfo[0 .. scriptName.length] == scriptName))
				pathInfo = pathInfo[scriptName.length .. $];

			requestUri = scriptName ~ pathInfo ~ (queryString.length ? ("?" ~ queryString) : "");

			iis = true; // FIXME HACK - used in byChunk below - see bugzilla 6339

			// FIXME: this works for apache and iis... but what about others?
		}


		auto ugh = decodeVariables(queryString, "&", &allGetNamesInOrder, &allGetValuesInOrder);
		getArray = assumeUnique(ugh);
		get = keepLastOf(getArray);


		// NOTE: on shitpache, you need to specifically forward this
		authorization = getenv("HTTP_AUTHORIZATION");
		// this is a hack because Apache is a shitload of fuck and
		// refuses to send the real header to us. Compatible
		// programs should send both the standard and X- versions

		// NOTE: if you have access to .htaccess or httpd.conf, you can make this
		// unnecessary with mod_rewrite, so it is commented

		//if(authorization.length == 0) // if the std is there, use it
		//	authorization = getenv("HTTP_X_AUTHORIZATION");

		// the REDIRECT_HTTPS check is here because with an Apache hack, the port can become wrong
		if(getenv("SERVER_PORT").length && getenv("REDIRECT_HTTPS") != "on")
			port = to!int(getenv("SERVER_PORT"));
		else
			port = 0; // this was probably called from the command line

		auto ae = getenv("HTTP_ACCEPT_ENCODING");
		if(ae.length && ae.indexOf("gzip") != -1)
			acceptsGzip = true;

		accept = getenv("HTTP_ACCEPT");
		lastEventId = getenv("HTTP_LAST_EVENT_ID");

		auto ka = getenv("HTTP_CONNECTION");
		if(ka.length && ka.asLowerCase().canFind("keep-alive"))
			keepAliveRequested = true;

		auto or = getenv("HTTP_ORIGIN");
			origin = or;

		auto rm = getenv("REQUEST_METHOD");
		if(rm.length)
			requestMethod = to!RequestMethod(getenv("REQUEST_METHOD"));
		else
			requestMethod = RequestMethod.CommandLine;

						// FIXME: hack on REDIRECT_HTTPS; this is there because the work app uses mod_rewrite which loses the https flag! So I set it with [E=HTTPS=%HTTPS] or whatever but then it gets translated to here so i want it to still work. This is arguably wrong but meh.
		https = (getenv("HTTPS") == "on" || getenv("REDIRECT_HTTPS") == "on");

		// FIXME: DOCUMENT_ROOT?

		// FIXME: what about PUT?
		if(
			requestMethod == RequestMethod.POST ||
			requestMethod == Cgi.RequestMethod.PATCH ||
			requestMethod == Cgi.RequestMethod.PUT ||
			requestMethod == Cgi.RequestMethod.QUERY ||
			requestMethod == Cgi.RequestMethod.CommandLine)
		{
			version(preserveData) // a hack to make forwarding simpler
				immutable(ubyte)[] data;
			size_t amountReceived = 0;
			auto contentType = getenv("CONTENT_TYPE");

			// FIXME: is this ever not going to be set? I guess it depends
			// on if the server de-chunks and buffers... seems like it has potential
			// to be slow if they did that. The spec says it is always there though.
			// And it has worked reliably for me all year in the live environment,
			// but some servers might be different.
			auto cls = getenv("CONTENT_LENGTH");
			auto contentLength = to!size_t(cls.length ? cls : "0");

			immutable originalContentLength = contentLength;
			if(contentLength) {
				if(maxContentLength > 0 && contentLength > maxContentLength) {
					setResponseStatus("413 Request entity too large");
					write("You tried to upload a file that is too large.");
					close();
					throw new Exception("POST too large");
				}
				prepareForIncomingDataChunks(contentType, contentLength);


				int processChunk(in ubyte[] chunk) {
					if(chunk.length > contentLength) {
						handleIncomingDataChunk(chunk[0..contentLength]);
						amountReceived += contentLength;
						contentLength = 0;
						return 1;
					} else {
						handleIncomingDataChunk(chunk);
						contentLength -= chunk.length;
						amountReceived += chunk.length;
					}
					if(contentLength == 0)
						return 1;

					onRequestBodyDataReceived(amountReceived, originalContentLength);
					return 0;
				}


				if(readdata is null) {
					foreach(ubyte[] chunk; stdin.byChunk(iis ? contentLength : 4096))
						if(processChunk(chunk))
							break;
				} else {
					// we have a custom data source..
					auto chunk = readdata();
					while(chunk.length) {
						if(processChunk(chunk))
							break;
						chunk = readdata();
					}
				}

				onRequestBodyDataReceived(amountReceived, originalContentLength);
				postArray = assumeUnique(pps._post);
				filesArray = assumeUnique(pps._files);
				files = keepLastOf(filesArray);
				post = keepLastOf(postArray);
				this.postBody = pps.postBody;
				this.requestContentType = contentType;
				cleanUpPostDataState();
			}

			version(preserveData)
				originalPostData = data;
		}
		// fixme: remote_user script name


		this.port = port;
		this.referrer = referrer;
		this.remoteAddress = remoteAddress;
		this.userAgent = userAgent;
		this.authorization = authorization;
		this.origin = origin;
		this.accept = accept;
		this.lastEventId = lastEventId;
		this.https = https;
		this.host = host;
		this.requestMethod = requestMethod;
		this.requestUri = requestUri;
		this.pathInfo = pathInfo;
		this.queryString = queryString;
	}

	/// Cleans up any temporary files. Do not use the object
	/// after calling this.
	///
	/// NOTE: it is called automatically by GenericMain
	// FIXME: this should be called if the constructor fails too, if it has created some garbage...
	void dispose() {
		foreach(file; files) {
			if(!file.contentInMemory)
				if(std.file.exists(file.contentFilename))
					std.file.remove(file.contentFilename);
		}
	}

	private {
		struct PostParserState {
			string contentType;
			string boundary;
			string localBoundary; // the ones used at the end or something lol
			bool isMultipart;
			bool needsSavedBody;

			ulong expectedLength;
			ulong contentConsumed;
			immutable(ubyte)[] buffer;

			// multipart parsing state
			int whatDoWeWant;
			bool weHaveAPart;
			string[] thisOnesHeaders;
			immutable(ubyte)[] thisOnesData;

			string postBody;

			UploadedFile piece;
			bool isFile = false;

			size_t memoryCommitted;

			// do NOT keep mutable references to these anywhere!
			// I assume they are unique in the constructor once we're all done getting data.
			string[][string] _post;
			UploadedFile[][string] _files;
		}

		PostParserState pps;
	}

	/// This represents a file the user uploaded via a POST request.
	static struct UploadedFile {
		/// If you want to create one of these structs for yourself from some data,
		/// use this function.
		static UploadedFile fromData(immutable(void)[] data, string name = null) {
			Cgi.UploadedFile f;
			f.filename = name;
			f.content = cast(immutable(ubyte)[]) data;
			f.contentInMemory = true;
			return f;
		}

		string name; 		/// The name of the form element.
		string filename; 	/// The filename the user set.
		string contentType; 	/// The MIME type the user's browser reported. (Not reliable.)

		/**
			For small files, cgi.d will buffer the uploaded file in memory, and make it
			directly accessible to you through the content member. I find this very convenient
			and somewhat efficient, since it can avoid hitting the disk entirely. (I
			often want to inspect and modify the file anyway!)

			I find the file is very large, it is undesirable to eat that much memory just
			for a file buffer. In those cases, if you pass a large enough value for maxContentLength
			to the constructor so they are accepted, cgi.d will write the content to a temporary
			file that you can re-read later.

			You can override this behavior by subclassing Cgi and overriding the protected
			handlePostChunk method. Note that the object is not initialized when you
			write that method - the http headers are available, but the cgi.post method
			is not. You may parse the file as it streams in using this method.


			Anyway, if the file is small enough to be in memory, contentInMemory will be
			set to true, and the content is available in the content member.

			If not, contentInMemory will be set to false, and the content saved in a file,
			whose name will be available in the contentFilename member.


			Tip: if you know you are always dealing with small files, and want the convenience
			of ignoring this member, construct Cgi with a small maxContentLength. Then, if
			a large file comes in, it simply throws an exception (and HTTP error response)
			instead of trying to handle it.

			The default value of maxContentLength in the constructor is for small files.
		*/
		bool contentInMemory = true; // the default ought to always be true
		immutable(ubyte)[] content; /// The actual content of the file, if contentInMemory == true
		string contentFilename; /// the file where we dumped the content, if contentInMemory == false. Note that if you want to keep it, you MUST move the file, since otherwise it is considered garbage when cgi is disposed.

		///
		ulong fileSize() const {
			if(contentInMemory)
				return content.length;
			import std.file;
			return std.file.getSize(contentFilename);

		}

		///
		void writeToFile(string filenameToSaveTo) const {
			import std.file;
			if(contentInMemory)
				std.file.write(filenameToSaveTo, content);
			else
				std.file.rename(contentFilename, filenameToSaveTo);
		}
	}

	// given a content type and length, decide what we're going to do with the data..
	protected void prepareForIncomingDataChunks(string contentType, ulong contentLength) {
		pps.expectedLength = contentLength;

		auto terminator = contentType.indexOf(";");
		if(terminator == -1)
			terminator = contentType.length;

		pps.contentType = contentType[0 .. terminator];
		auto b = contentType[terminator .. $];
		if(b.length) {
			auto idx = b.indexOf("boundary=");
			if(idx != -1) {
				pps.boundary = b[idx + "boundary=".length .. $];
				pps.localBoundary = "\r\n--" ~ pps.boundary;
			}
		}

		// while a content type SHOULD be sent according to the RFC, it is
		// not required. We're told we SHOULD guess by looking at the content
		// but it seems to me that this only happens when it is urlencoded.
		if(pps.contentType == "application/x-www-form-urlencoded" || pps.contentType == "") {
			pps.isMultipart = false;
			pps.needsSavedBody = false;
		} else if(pps.contentType == "multipart/form-data") {
			pps.isMultipart = true;
			enforce(pps.boundary.length, "no boundary");
		} else if(pps.contentType == "text/xml") { // FIXME: could this be special and load the post params
			// save the body so the application can handle it
			pps.isMultipart = false;
			pps.needsSavedBody = true;
		} else if(pps.contentType == "application/json") { // FIXME: this could prolly try to load post params too
			// save the body so the application can handle it
			pps.needsSavedBody = true;
			pps.isMultipart = false;
		} else {
			// the rest is 100% handled by the application. just save the body and send it to them
			pps.needsSavedBody = true;
			pps.isMultipart = false;
		}
	}

	// handles streaming POST data. If you handle some other content type, you should
	// override this. If the data isn't the content type you want, you ought to call
	// super.handleIncomingDataChunk so regular forms and files still work.

	// FIXME: I do some copying in here that I'm pretty sure is unnecessary, and the
	// file stuff I'm sure is inefficient. But, my guess is the real bottleneck is network
	// input anyway, so I'm not going to get too worked up about it right now.
	protected void handleIncomingDataChunk(const(ubyte)[] chunk) {
		if(chunk.length == 0)
			return;
		assert(chunk.length <= 32 * 1024 * 1024); // we use chunk size as a memory constraint thing, so
							// if we're passed big chunks, it might throw unnecessarily.
							// just pass it smaller chunks at a time.
		if(pps.isMultipart) {
			// multipart/form-data


			// FIXME: this might want to be factored out and factorized
			// need to make sure the stream hooks actually work.
			void pieceHasNewContent() {
				// we just grew the piece's buffer. Do we have to switch to file backing?
				if(pps.piece.contentInMemory) {
					if(pps.piece.content.length <= 10 * 1024 * 1024)
						// meh, I'm ok with it.
						return;
					else {
						// this is too big.
						if(!pps.isFile)
							throw new Exception("Request entity too large"); // a variable this big is kinda ridiculous, just reject it.
						else {
							// a file this large is probably acceptable though... let's use a backing file.
							pps.piece.contentInMemory = false;
							// FIXME: say... how do we intend to delete these things? cgi.dispose perhaps.

							int count = 0;
							pps.piece.contentFilename = getTempDirectory() ~ "arsd_cgi_uploaded_file_" ~ to!string(getUtcTime()) ~ "-" ~ to!string(count);
							// odds are this loop will never be entered, but we want it just in case.
							while(std.file.exists(pps.piece.contentFilename)) {
								count++;
								pps.piece.contentFilename = getTempDirectory() ~ "arsd_cgi_uploaded_file_" ~ to!string(getUtcTime()) ~ "-" ~ to!string(count);
							}
							// I hope this creates the file pretty quickly, or the loop might be useless...
							// FIXME: maybe I should write some kind of custom transaction here.
							std.file.write(pps.piece.contentFilename, pps.piece.content);

							pps.piece.content = null;
						}
					}
				} else {
					// it's already in a file, so just append it to what we have
					if(pps.piece.content.length) {
						// FIXME: this is surely very inefficient... we'll be calling this by 4kb chunk...
						std.file.append(pps.piece.contentFilename, pps.piece.content);
						pps.piece.content = null;
					}
				}
			}


			void commitPart() {
				if(!pps.weHaveAPart)
					return;

				pieceHasNewContent(); // be sure the new content is handled every time

				if(pps.isFile) {
					// I'm not sure if other environments put files in post or not...
					// I used to not do it, but I think I should, since it is there...
					pps._post[pps.piece.name] ~= pps.piece.filename;
					pps._files[pps.piece.name] ~= pps.piece;

					allPostNamesInOrder ~= pps.piece.name;
					allPostValuesInOrder ~= pps.piece.filename;
				} else {
					pps._post[pps.piece.name] ~= cast(string) pps.piece.content;

					allPostNamesInOrder ~= pps.piece.name;
					allPostValuesInOrder ~= cast(string) pps.piece.content;
				}

				/*
				stderr.writeln("RECEIVED: ", pps.piece.name, "=",
					pps.piece.content.length < 1000
					?
					to!string(pps.piece.content)
					:
					"too long");
				*/

				// FIXME: the limit here
				pps.memoryCommitted += pps.piece.content.length;

				pps.weHaveAPart = false;
				pps.whatDoWeWant = 1;
				pps.thisOnesHeaders = null;
				pps.thisOnesData = null;

				pps.piece = UploadedFile.init;
				pps.isFile = false;
			}

			void acceptChunk() {
				pps.buffer ~= chunk;
				chunk = null; // we've consumed it into the buffer, so keeping it just brings confusion
			}

			immutable(ubyte)[] consume(size_t howMuch) {
				pps.contentConsumed += howMuch;
				auto ret = pps.buffer[0 .. howMuch];
				pps.buffer = pps.buffer[howMuch .. $];
				return ret;
			}

			dataConsumptionLoop: do {
			switch(pps.whatDoWeWant) {
				default: assert(0);
				case 0:
					acceptChunk();
					// the format begins with two extra leading dashes, then we should be at the boundary
					if(pps.buffer.length < 2)
						return;
					assert(pps.buffer[0] == '-', "no leading dash");
					consume(1);
					assert(pps.buffer[0] == '-', "no second leading dash");
					consume(1);

					pps.whatDoWeWant = 1;
					goto case 1;
				/* fallthrough */
				case 1: // looking for headers
					// here, we should be lined up right at the boundary, which is followed by a \r\n

					// want to keep the buffer under control in case we're under attack
					//stderr.writeln("here once");
					//if(pps.buffer.length + chunk.length > 70 * 1024) // they should be < 1 kb really....
					//	throw new Exception("wtf is up with the huge mime part headers");

					acceptChunk();

					if(pps.buffer.length < pps.boundary.length)
						return; // not enough data, since there should always be a boundary here at least

					if(pps.contentConsumed + pps.boundary.length + 6 == pps.expectedLength) {
						assert(pps.buffer.length == pps.boundary.length + 4 + 2); // --, --, and \r\n
						// we *should* be at the end here!
						assert(pps.buffer[0] == '-');
						consume(1);
						assert(pps.buffer[0] == '-');
						consume(1);

						// the message is terminated by --BOUNDARY--\r\n (after a \r\n leading to the boundary)
						assert(pps.buffer[0 .. pps.boundary.length] == cast(const(ubyte[])) pps.boundary,
							"not lined up on boundary " ~ pps.boundary);
						consume(pps.boundary.length);

						assert(pps.buffer[0] == '-');
						consume(1);
						assert(pps.buffer[0] == '-');
						consume(1);

						assert(pps.buffer[0] == '\r');
						consume(1);
						assert(pps.buffer[0] == '\n');
						consume(1);

						assert(pps.buffer.length == 0);
						assert(pps.contentConsumed == pps.expectedLength);
						break dataConsumptionLoop; // we're done!
					} else {
						// we're not done yet. We should be lined up on a boundary.

						// But, we want to ensure the headers are here before we consume anything!
						auto headerEndLocation = locationOf(pps.buffer, "\r\n\r\n");
						if(headerEndLocation == -1)
							return; // they *should* all be here, so we can handle them all at once.

						assert(pps.buffer[0 .. pps.boundary.length] == cast(const(ubyte[])) pps.boundary,
							"not lined up on boundary " ~ pps.boundary);

						consume(pps.boundary.length);
						// the boundary is always followed by a \r\n
						assert(pps.buffer[0] == '\r');
						consume(1);
						assert(pps.buffer[0] == '\n');
						consume(1);
					}

					// re-running since by consuming the boundary, we invalidate the old index.
					auto headerEndLocation = locationOf(pps.buffer, "\r\n\r\n");
					assert(headerEndLocation >= 0, "no header");
					auto thisOnesHeaders = pps.buffer[0..headerEndLocation];

					consume(headerEndLocation + 4); // The +4 is the \r\n\r\n that caps it off

					pps.thisOnesHeaders = split(cast(string) thisOnesHeaders, "\r\n");

					// now we'll parse the headers
					foreach(h; pps.thisOnesHeaders) {
						auto p = h.indexOf(":");
						assert(p != -1, "no colon in header, got " ~ to!string(pps.thisOnesHeaders));
						string hn = h[0..p];
						string hv = h[p+2..$];

						switch(hn.toLower) {
							default: assert(0);
							case "content-disposition":
								auto info = hv.split("; ");
								foreach(i; info[1..$]) { // skipping the form-data
									auto o = i.split("="); // FIXME
									string pn = o[0];
									string pv = o[1][1..$-1];

									if(pn == "name") {
										pps.piece.name = pv;
									} else if (pn == "filename") {
										pps.piece.filename = pv;
										pps.isFile = true;
									}
								}
							break;
							case "content-type":
								pps.piece.contentType = hv;
							break;
						}
					}

					pps.whatDoWeWant++; // move to the next step - the data
				break;
				case 2:
					// when we get here, pps.buffer should contain our first chunk of data

					if(pps.buffer.length + chunk.length > 8 * 1024 * 1024) // we might buffer quite a bit but not much
						throw new Exception("wtf is up with the huge mime part buffer");

					acceptChunk();

					// so the trick is, we want to process all the data up to the boundary,
					// but what if the chunk's end cuts the boundary off? If we're unsure, we
					// want to wait for the next chunk. We start by looking for the whole boundary
					// in the buffer somewhere.

					auto boundaryLocation = locationOf(pps.buffer, pps.localBoundary);
					// assert(boundaryLocation != -1, "should have seen "~to!string(cast(ubyte[]) pps.localBoundary)~" in " ~ to!string(pps.buffer));
					if(boundaryLocation != -1) {
						// this is easy - we can see it in it's entirety!

						pps.piece.content ~= consume(boundaryLocation);

						assert(pps.buffer[0] == '\r');
						consume(1);
						assert(pps.buffer[0] == '\n');
						consume(1);
						assert(pps.buffer[0] == '-');
						consume(1);
						assert(pps.buffer[0] == '-');
						consume(1);
						// the boundary here is always preceded by \r\n--, which is why we used localBoundary instead of boundary to locate it. Cut that off.
						pps.weHaveAPart = true;
						pps.whatDoWeWant = 1; // back to getting headers for the next part

						commitPart(); // we're done here
					} else {
						// we can't see the whole thing, but what if there's a partial boundary?

						enforce(pps.localBoundary.length < 128); // the boundary ought to be less than a line...
						assert(pps.localBoundary.length > 1); // should already be sane but just in case
						bool potentialBoundaryFound = false;

						boundaryCheck: for(int a = 1; a < pps.localBoundary.length; a++) {
							// we grow the boundary a bit each time. If we think it looks the
							// same, better pull another chunk to be sure it's not the end.
							// Starting small because exiting the loop early is desirable, since
							// we're not keeping any ambiguity and 1 / 256 chance of exiting is
							// the best we can do.
							if(a > pps.buffer.length)
								break; // FIXME: is this right?
							assert(a <= pps.buffer.length);
							assert(a > 0);
							if(std.algorithm.endsWith(pps.buffer, pps.localBoundary[0 .. a])) {
								// ok, there *might* be a boundary here, so let's
								// not treat the end as data yet. The rest is good to
								// use though, since if there was a boundary there, we'd
								// have handled it up above after locationOf.

								pps.piece.content ~= pps.buffer[0 .. $ - a];
								consume(pps.buffer.length - a);
								pieceHasNewContent();
								potentialBoundaryFound = true;
								break boundaryCheck;
							}
						}

						if(!potentialBoundaryFound) {
							// we can consume the whole thing
							pps.piece.content ~= pps.buffer;
							pieceHasNewContent();
							consume(pps.buffer.length);
						} else {
							// we found a possible boundary, but there was
							// insufficient data to be sure.
							assert(pps.buffer == cast(const(ubyte[])) pps.localBoundary[0 .. pps.buffer.length]);

							return; // wait for the next chunk.
						}
					}
			}
			} while(pps.buffer.length);

			// btw all boundaries except the first should have a \r\n before them
		} else {
			// application/x-www-form-urlencoded and application/json

				// not using maxContentLength because that might be cranked up to allow
				// large file uploads. We can handle them, but a huge post[] isn't any good.
			if(pps.buffer.length + chunk.length > 24 * 1024 * 1024) // surely this is plenty big enough
				throw new Exception("wtf is up with such a gigantic form submission????");

			pps.buffer ~= chunk;

			// simple handling, but it works... until someone bombs us with gigabytes of crap at least...
			if(pps.buffer.length == pps.expectedLength) {
				if(pps.needsSavedBody)
					pps.postBody = cast(string) pps.buffer;
				else
					pps._post = decodeVariables(cast(string) pps.buffer, "&", &allPostNamesInOrder, &allPostValuesInOrder);
				version(preserveData)
					originalPostData = pps.buffer;
			} else {
				// just for debugging
			}
		}
	}

	protected void cleanUpPostDataState() {
		pps = PostParserState.init;
	}

	/// you can override this function to somehow react
	/// to an upload in progress.
	///
	/// Take note that parts of the CGI object is not yet
	/// initialized! Stuff from HTTP headers, including get[], is usable.
	/// But, none of post[] is usable, and you cannot write here. That's
	/// why this method is const - mutating the object won't do much anyway.
	///
	/// My idea here was so you can output a progress bar or
	/// something to a cooperative client (see arsd.rtud for a potential helper)
	///
	/// The default is to do nothing. Subclass cgi and use the
	/// CustomCgiMain mixin to do something here.
	void onRequestBodyDataReceived(size_t receivedSoFar, size_t totalExpected) const {
		// This space intentionally left blank.
	}

	/// Initializes the cgi from completely raw HTTP data. The ir must have a Socket source.
	/// *closeConnection will be set to true if you should close the connection after handling this request
	this(BufferedInputRange ir, bool* closeConnection) {
		isCalledWithCommandLineArguments = false;
		import al = std.algorithm;

		immutable(ubyte)[] data;

		void rdo(const(ubyte)[] d) {
		//import std.stdio; writeln(d);
			sendAll(ir.source, d);
		}

		auto ira = ir.source.remoteAddress();
		auto irLocalAddress = ir.source.localAddress();

		ushort port = 80;
		if(auto ia = cast(InternetAddress) irLocalAddress) {
			port = ia.port;
		} else if(auto ia = cast(Internet6Address) irLocalAddress) {
			port = ia.port;
		}

		// that check for UnixAddress is to work around a Phobos bug
		// see: https://github.com/dlang/phobos/pull/7383
		// but this might be more useful anyway tbh for this case
		version(Posix)
		this(ir, ira is null ? null : cast(UnixAddress) ira ? "unix:" : ira.toString(), port, 0, false, &rdo, null, closeConnection);
		else
		this(ir, ira is null ? null : ira.toString(), port, 0, false, &rdo, null, closeConnection);
	}

	/**
		Initializes it from raw HTTP request data. GenericMain uses this when you compile with -version=embedded_httpd.

		NOTE: If you are behind a reverse proxy, the values here might not be what you expect.... it will use X-Forwarded-For for remote IP and X-Forwarded-Host for host

		Params:
			inputData = the incoming data, including headers and other raw http data.
				When the constructor exits, it will leave this range exactly at the start of
				the next request on the connection (if there is one).

			address = the IP address of the remote user
			_port = the port number of the connection
			pathInfoStarts = the offset into the path component of the http header where the SCRIPT_NAME ends and the PATH_INFO begins.
			_https = if this connection is encrypted (note that the input data must not actually be encrypted)
			_rawDataOutput = delegate to accept response data. It should write to the socket or whatever; Cgi does all the needed processing to speak http.
			_flush = if _rawDataOutput buffers, this delegate should flush the buffer down the wire
			closeConnection = if the request asks to close the connection, *closeConnection == true.
	*/
	this(
		BufferedInputRange inputData,
//		string[] headers, immutable(ubyte)[] data,
		string address, ushort _port,
		int pathInfoStarts = 0, // use this if you know the script name, like if this is in a folder in a bigger web environment
		bool _https = false,
		void delegate(const(ubyte)[]) _rawDataOutput = null,
		void delegate() _flush = null,
		// this pointer tells if the connection is supposed to be closed after we handle this
		bool* closeConnection = null)
	{
		// these are all set locally so the loop works
		// without triggering errors in dmd 2.064
		// we go ahead and set them at the end of it to the this version
		int port;
		string referrer;
		string remoteAddress;
		string userAgent;
		string authorization;
		string origin;
		string accept;
		string lastEventId;
		bool https;
		string host;
		RequestMethod requestMethod;
		string requestUri;
		string pathInfo;
		string queryString;
		string scriptName;
		string[string] get;
		string[][string] getArray;
		bool keepAliveRequested;
		bool acceptsGzip;
		string cookie;



		environmentVariables = cast(const) environment.toAA;

		idlol = inputData;

		isCalledWithCommandLineArguments = false;

		https = _https;
		port = _port;

		rawDataOutput = _rawDataOutput;
		flushDelegate = _flush;
		nph = true;

		remoteAddress = address;

		// streaming parser
		import al = std.algorithm;

			// FIXME: tis cast is technically wrong, but Phobos deprecated al.indexOf... for some reason.
		auto idx = indexOf(cast(string) inputData.front(), "\r\n\r\n");
		while(idx == -1) {
			inputData.popFront(0);
			idx = indexOf(cast(string) inputData.front(), "\r\n\r\n");
		}

		assert(idx != -1);


		string contentType = "";
		string[string] requestHeadersHere;

		size_t contentLength;

		bool isChunked;

		{
			import core.runtime;
			scriptFileName = Runtime.args.length ? Runtime.args[0] : null;
		}


		int headerNumber = 0;
		foreach(line; al.splitter(inputData.front()[0 .. idx], "\r\n"))
		if(line.length) {
			headerNumber++;
			auto header = cast(string) line.idup;
			if(headerNumber == 1) {
				// request line
				auto parts = al.splitter(header, " ");
				if(parts.front == "PRI") {
					// this is an HTTP/2.0 line - "PRI * HTTP/2.0" - which indicates their payload will follow
					// we're going to immediately refuse this, im not interested in implementing http2 (it is unlikely
					// to bring me benefit)
					throw new HttpVersionNotSupportedException();
				}
				requestMethod = to!RequestMethod(parts.front);
				parts.popFront();
				requestUri = parts.front;

				// FIXME:  the requestUri could be an absolute path!!! should I rename it or something?
				scriptName = requestUri[0 .. pathInfoStarts];

				auto question = requestUri.indexOf("?");
				if(question == -1) {
					queryString = "";
					// FIXME: double check, this might be wrong since it could be url encoded
					pathInfo = requestUri[pathInfoStarts..$];
				} else {
					queryString = requestUri[question+1..$];
					pathInfo = requestUri[pathInfoStarts..question];
				}

				auto ugh = decodeVariables(queryString, "&", &allGetNamesInOrder, &allGetValuesInOrder);
				getArray = cast(string[][string]) assumeUnique(ugh);

				if(header.indexOf("HTTP/1.0") != -1) {
					http10 = true;
					autoBuffer = true;
					if(closeConnection) {
						// on http 1.0, close is assumed (unlike http/1.1 where we assume keep alive)
						*closeConnection = true;
					}
				}
			} else {
				// other header
				auto colon = header.indexOf(":");
				if(colon == -1)
					throw new Exception("HTTP headers should have a colon!");
				string name = header[0..colon].toLower;
				string value = header[colon+2..$]; // skip the colon and the space

				requestHeadersHere[name] = value;

				if (name == "accept") {
					accept = value;
				}
				else if (name == "origin") {
					origin = value;
				}
				else if (name == "connection") {
					if(value == "close" && closeConnection)
						*closeConnection = true;
					if(value.asLowerCase().canFind("keep-alive")) {
						keepAliveRequested = true;

						// on http 1.0, the connection is closed by default,
						// but not if they request keep-alive. then we don't close
						// anymore - undoing the set above
						if(http10 && closeConnection) {
							*closeConnection = false;
						}
					}
				}
				else if (name == "transfer-encoding") {
					if(value == "chunked")
						isChunked = true;
				}
				else if (name == "last-event-id") {
					lastEventId = value;
				}
				else if (name == "authorization") {
					authorization = value;
				}
				else if (name == "content-type") {
					contentType = value;
				}
				else if (name == "content-length") {
					contentLength = to!size_t(value);
				}
				else if (name == "x-forwarded-for") {
					remoteAddress = value;
				}
				else if (name == "x-forwarded-host" || name == "host") {
					if(name != "host" || host is null)
						host = value;
				}
				// FIXME: https://tools.ietf.org/html/rfc7239
				else if (name == "accept-encoding") {
					if(value.indexOf("gzip") != -1)
						acceptsGzip = true;
				}
				else if (name == "user-agent") {
					userAgent = value;
				}
				else if (name == "referer") {
					referrer = value;
				}
				else if (name == "cookie") {
					cookie ~= value;
				} else if(name == "expect") {
					if(value == "100-continue") {
						// FIXME we should probably give user code a chance
						// to process and reject but that needs to be virtual,
						// perhaps part of the CGI redesign.

						// FIXME: if size is > max content length it should
						// also fail at this point.
						_rawDataOutput(cast(ubyte[]) "HTTP/1.1 100 Continue\r\n\r\n");

						// FIXME: let the user write out 103 early hints too
					}
				}
				// else
				// ignore it

			}
		}

		inputData.consume(idx + 4);
		// done

		requestHeaders = assumeUnique(requestHeadersHere);

		ByChunkRange dataByChunk;

		// reading Content-Length type data
		// We need to read up the data we have, and write it out as a chunk.
		if(!isChunked) {
			dataByChunk = byChunk(inputData, contentLength);
		} else {
			// chunked requests happen, but not every day. Since we need to know
			// the content length (for now, maybe that should change), we'll buffer
			// the whole thing here instead of parse streaming. (I think this is what Apache does anyway in cgi modes)
			auto data = dechunk(inputData);

			// set the range here
			dataByChunk = byChunk(data);
			contentLength = data.length;
		}

		assert(dataByChunk !is null);

		if(contentLength) {
			prepareForIncomingDataChunks(contentType, contentLength);
			foreach(dataChunk; dataByChunk) {
				handleIncomingDataChunk(dataChunk);
			}
			postArray = assumeUnique(pps._post);
			filesArray = assumeUnique(pps._files);
			files = keepLastOf(filesArray);
			post = keepLastOf(postArray);
			postBody = pps.postBody;
			this.requestContentType = contentType;

			cleanUpPostDataState();
		}

		this.port = port;
		this.referrer = referrer;
		this.remoteAddress = remoteAddress;
		this.userAgent = userAgent;
		this.authorization = authorization;
		this.origin = origin;
		this.accept = accept;
		this.lastEventId = lastEventId;
		this.https = https;
		this.host = host;
		this.requestMethod = requestMethod;
		this.requestUri = requestUri;
		this.pathInfo = pathInfo;
		this.queryString = queryString;

		this.scriptName = scriptName;
		this.get = keepLastOf(getArray);
		this.getArray = cast(immutable) getArray;
		this.keepAliveRequested = keepAliveRequested;
		this.acceptsGzip = acceptsGzip;
		this.cookie = cookie;

		cookiesArray = getCookieArray();
		cookies = keepLastOf(cookiesArray);

	}
	BufferedInputRange idlol;

	private immutable(string[string]) keepLastOf(in string[][string] arr) {
		string[string] ca;
		foreach(k, v; arr)
			ca[k] = v[$-1];

		return assumeUnique(ca);
	}

	// FIXME duplication
	private immutable(UploadedFile[string]) keepLastOf(in UploadedFile[][string] arr) {
		UploadedFile[string] ca;
		foreach(k, v; arr)
			ca[k] = v[$-1];

		return assumeUnique(ca);
	}


	private immutable(string[][string]) getCookieArray() {
		auto forTheLoveOfGod = decodeVariables(cookie, "; ");
		return assumeUnique(forTheLoveOfGod);
	}

	/++
		Very simple method to require a basic auth username and password.
		If the http request doesn't include the required credentials, it throws a
		HTTP 401 error, and an exception to cancel your handler. Do NOT catch the
		`AuthorizationRequiredException` exception thrown by this if you want the
		http basic auth prompt to work for the user!

		Note: basic auth does not provide great security, especially over unencrypted HTTP;
		the user's credentials are sent in plain text on every request.

		If you are using Apache, the HTTP_AUTHORIZATION variable may not be sent to the
		application. Either use Apache's built in methods for basic authentication, or add
		something along these lines to your server configuration:

		     ```
		     RewriteEngine On
		     RewriteCond %{HTTP:Authorization} ^(.*)
		     RewriteRule ^(.*) - [E=HTTP_AUTHORIZATION:%1]
		     ```

		To ensure the necessary data is available to cgi.d.

		History:
			The overload with the `checker` callback was added July 29, 2025.
	+/
	void requireBasicAuth(string user, string pass, string message = null, string file = __FILE__, size_t line = __LINE__) {
		if(authorization != "Basic " ~ Base64.encode(cast(immutable(ubyte)[]) (user ~ ":" ~ pass))) {
			throw new AuthorizationRequiredException("Basic", message, file, line);
		}
	}

	/+
	/// ditto
	void requireBasicAuth(scope bool delegate(string user, string pass) checker, string message = null, string file = __FILE__, size_t line = __LINE__) {
		// FIXME
		/+
		if(authorization != "Basic " ~ Base64.encode(cast(immutable(ubyte)[]) (user ~ ":" ~ pass))) {
			throw new AuthorizationRequiredException("Basic", message, file, line);
		}
		+/
	}
	+/


	/// Very simple caching controls - setCache(false) means it will never be cached. Good for rapidly updated or sensitive sites.
	/// setCache(true) means it will always be cached for as long as possible. Best for static content.
	/// Use setResponseExpires and updateResponseExpires for more control
	void setCache(bool allowCaching) {
		noCache = !allowCaching;
	}

	/// Set to true and use cgi.write(data, true); to send a gzipped response to browsers
	/// who can accept it
	bool gzipResponse;

	immutable bool acceptsGzip;
	immutable bool keepAliveRequested;

	/// Set to true if and only if this was initialized with command line arguments
	immutable bool isCalledWithCommandLineArguments;

	/// This gets a full url for the current request, including port, protocol, host, path, and query
	string getCurrentCompleteUri() const {
		ushort defaultPort = https ? 443 : 80;

		string uri = "http";
		if(https)
			uri ~= "s";
		uri ~= "://";
		uri ~= host;
		/+ // the host has the port so p sure this never needed, cgi on apache and embedded http all do the right hting now
		version(none)
		if(!(!port || port == defaultPort)) {
			uri ~= ":";
			uri ~= to!string(port);
		}
		+/
		uri ~= requestUri;
		return uri;
	}

	/// You can override this if your site base url isn't the same as the script name
	string logicalScriptName() const {
		return scriptName;
	}

	/++
		Sets the HTTP status of the response. For example, "404 File Not Found" or "500 Internal Server Error".
		It assumes "200 OK", and automatically changes to "302 Found" if you call setResponseLocation().
		Note setResponseStatus() must be called *before* you write() any data to the output.

		History:
			The `int` overload was added on January 11, 2021.
	+/
	void setResponseStatus(string status) {
		assert(!outputtedResponseData);
		responseStatus = status;
	}
	/// ditto
	void setResponseStatus(int statusCode) {
		setResponseStatus(getHttpCodeText(statusCode));
	}
	private string responseStatus = null;

	/// Returns true if it is still possible to output headers
	bool canOutputHeaders() {
		return !isClosed && !outputtedResponseData;
	}

	/// Sets the location header, which the browser will redirect the user to automatically.
	/// Note setResponseLocation() must be called *before* you write() any data to the output.
	/// The optional important argument is used if it's a default suggestion rather than something to insist upon.
	void setResponseLocation(string uri, bool important = true, string status = null) {
		if(!important && isCurrentResponseLocationImportant)
			return; // important redirects always override unimportant ones

		if(uri is null) {
			responseStatus = "200 OK";
			responseLocation = null;
			isCurrentResponseLocationImportant = important;
			return; // this just cancels the redirect
		}

		assert(!outputtedResponseData);
		if(status is null)
			responseStatus = "302 Found";
		else
			responseStatus = status;

		responseLocation = uri.strip;
		isCurrentResponseLocationImportant = important;
	}
	protected string responseLocation = null;
	private bool isCurrentResponseLocationImportant = false;

	/// Sets the Expires: http header. See also: updateResponseExpires, setPublicCaching
	/// The parameter is in unix_timestamp * 1000. Try setResponseExpires(getUTCtime() + SOME AMOUNT) for normal use.
	/// Note: the when parameter is different than setCookie's expire parameter.
	void setResponseExpires(long when, bool isPublic = false) {
		responseExpires = when;
		setCache(true); // need to enable caching so the date has meaning

		responseIsPublic = isPublic;
		responseExpiresRelative = false;
	}

	/// Sets a cache-control max-age header for whenFromNow, in seconds.
	void setResponseExpiresRelative(int whenFromNow, bool isPublic = false) {
		responseExpires = whenFromNow;
		setCache(true); // need to enable caching so the date has meaning

		responseIsPublic = isPublic;
		responseExpiresRelative = true;
	}
	private long responseExpires = long.min;
	private bool responseIsPublic = false;
	private bool responseExpiresRelative = false;

	/// This is like setResponseExpires, but it can be called multiple times. The setting most in the past is the one kept.
	/// If you have multiple functions, they all might call updateResponseExpires about their own return value. The program
	/// output as a whole is as cacheable as the least cachable part in the chain.

	/// setCache(false) always overrides this - it is, by definition, the strictest anti-cache statement available. If your site outputs sensitive user data, you should probably call setCache(false) when you do, to ensure no other functions will cache the content, as it may be a privacy risk.
	/// Conversely, setting here overrides setCache(true), since any expiration date is in the past of infinity.
	void updateResponseExpires(long when, bool isPublic) {
		if(responseExpires == long.min)
			setResponseExpires(when, isPublic);
		else if(when < responseExpires)
			setResponseExpires(when, responseIsPublic && isPublic); // if any part of it is private, it all is
	}

	/*
	/// Set to true if you want the result to be cached publically - that is, is the content shared?
	/// Should generally be false if the user is logged in. It assumes private cache only.
	/// setCache(true) also turns on public caching, and setCache(false) sets to private.
	void setPublicCaching(bool allowPublicCaches) {
		publicCaching = allowPublicCaches;
	}
	private bool publicCaching = false;
	*/

	/++
		History:
			Added January 11, 2021
	+/
	enum SameSitePolicy {
		Lax,
		Strict,
		None
	}

	/++
		Sets an HTTP cookie, automatically encoding the data to the correct string.
		expiresIn is how many milliseconds in the future the cookie will expire.
		TIP: to make a cookie accessible from subdomains, set the domain to .yourdomain.com.
		Note setCookie() must be called *before* you write() any data to the output.

		History:
			Parameter `sameSitePolicy` was added on January 11, 2021.
	+/
	void setCookie(string name, string data, long expiresIn = 0, string path = null, string domain = null, bool httpOnly = false, bool secure = false, SameSitePolicy sameSitePolicy = SameSitePolicy.Lax) {
		assert(!outputtedResponseData);
		string cookie = encodeUriComponent(name) ~ "=";
		cookie ~= encodeUriComponent(data);
		if(path !is null)
			cookie ~= "; path=" ~ path;
		// FIXME: should I just be using max-age here? (also in cache below)
		if(expiresIn != 0)
			cookie ~= "; expires=" ~ printDate(cast(DateTime) Clock.currTime(UTC()) + dur!"msecs"(expiresIn));
		if(domain !is null)
			cookie ~= "; domain=" ~ domain;
		if(secure == true)
			cookie ~= "; Secure";
		if(httpOnly == true )
			cookie ~= "; HttpOnly";
		final switch(sameSitePolicy) {
			case SameSitePolicy.Lax:
				cookie ~= "; SameSite=Lax";
			break;
			case SameSitePolicy.Strict:
				cookie ~= "; SameSite=Strict";
			break;
			case SameSitePolicy.None:
				cookie ~= "; SameSite=None";
				assert(secure); // cookie spec requires this now, see: https://developer.mozilla.org/en-US/docs/Web/HTTP/Headers/Set-Cookie/SameSite
			break;
		}

		if(auto idx = name in cookieIndexes) {
			responseCookies[*idx] = cookie;
		} else {
			cookieIndexes[name] = responseCookies.length;
			responseCookies ~= cookie;
		}
	}
	private string[] responseCookies;
	private size_t[string] cookieIndexes;

	/// Clears a previously set cookie with the given name, path, and domain.
	void clearCookie(string name, string path = null, string domain = null) {
		assert(!outputtedResponseData);
		setCookie(name, "", 1, path, domain);
	}

	/// Sets the content type of the response, for example "text/html" (the default) for HTML, or "image/png" for a PNG image
	void setResponseContentType(string ct) {
		assert(!outputtedResponseData);
		responseContentType = ct;
	}
	private string responseContentType = null;

	/++
		Adds a custom header. If you call this twice with the same settings, the header will be duplicated.


		It should be the name: value, but without any line terminator, for example: `header("X-My-Header: Some value");`, or you can pass header name and value separately, like `header("X-My-Header", "Some value");`.

		Note you should use the specialized functions in this object if possible to avoid duplicates in the output.

		History:
			The overload with separate name and value arguments was added December 5, 2026.
	+/
	void header(string h) {
		customHeaders ~= h;
	}

	/// ditto
	void header(string name, string value) {
		header(name ~ ": " ~ value);
	}

	/++
		I named the original function `header` after PHP, but this pattern more fits
		the rest of the Cgi object.

		Either name are allowed.

		History:
			Alias added June 17, 2022.
	+/
	alias setResponseHeader = header;

	private string[] customHeaders;
	private bool websocketMode;

	void flushHeaders(const(void)[] t, bool isAll = false) {
		StackBuffer buffer = StackBuffer(0);

		prepHeaders(t, isAll, &buffer);

		if(rawDataOutput !is null)
			rawDataOutput(cast(const(ubyte)[]) buffer.get());
		else {
			stdout.rawWrite(buffer.get());
		}
	}

	private void prepHeaders(const(void)[] t, bool isAll, StackBuffer* buffer) {
		bool hasContent = responseStatus != "204 No Content";

		string terminator = "\n";
		if(rawDataOutput !is null)
			terminator = "\r\n";

		if(responseStatus !is null) {
			if(nph) {
				if(http10)
					buffer.add("HTTP/1.0 ", responseStatus, terminator);
				else
					buffer.add("HTTP/1.1 ", responseStatus, terminator);
			} else
				buffer.add("Status: ", responseStatus, terminator);
		} else if (nph) {
			if(http10)
				buffer.add("HTTP/1.0 200 OK", terminator);
			else
				buffer.add("HTTP/1.1 200 OK", terminator);
		} else {
			buffer.add("Status: ", "200 OK", terminator);
		}

		if(websocketMode)
			goto websocket;

		if(nph) { // we're responsible for setting the date too according to http 1.1
			char[29] db = void;
			printDateToBuffer(cast(DateTime) Clock.currTime(UTC()), db[]);
			buffer.add("Date: ", db[], terminator);
		}

		// FIXME: what if the user wants to set his own content-length?
		// The custom header function can do it, so maybe that's best.
		// Or we could reuse the isAll param.
		if(responseLocation !is null) {
			buffer.add("Location: ", responseLocation, terminator);
		}
		if(!noCache && responseExpires != long.min) { // an explicit expiration date is set
			if(responseExpiresRelative) {
				buffer.add("Cache-Control: ", responseIsPublic ? "public" : "private", ", max-age=");
				buffer.add(responseExpires);
				buffer.add(", no-cache=\"set-cookie, set-cookie2\"", terminator);
			} else {
				auto expires = SysTime(unixTimeToStdTime(cast(int)(responseExpires / 1000)), UTC());
				char[29] db = void;
				printDateToBuffer(cast(DateTime) expires, db[]);
				buffer.add("Expires: ", db[], terminator);
				// FIXME: assuming everything is private unless you use nocache - generally right for dynamic pages, but not necessarily
				buffer.add("Cache-Control: ", (responseIsPublic ? "public" : "private"), ", no-cache=\"set-cookie, set-cookie2\"");
				buffer.add(terminator);
			}
		}
		if(responseCookies !is null && responseCookies.length > 0) {
			foreach(c; responseCookies)
				buffer.add("Set-Cookie: ", c, terminator);
		}
		if(noCache) { // we specifically do not want caching (this is actually the default)
			buffer.add("Cache-Control: private, no-cache=\"set-cookie\"", terminator);
			buffer.add("Expires: 0", terminator);
			buffer.add("Pragma: no-cache", terminator);
		} else {
			if(responseExpires == long.min) { // caching was enabled, but without a date set - that means assume cache forever
				buffer.add("Cache-Control: public", terminator);
				buffer.add("Expires: Tue, 31 Dec 2030 14:00:00 GMT", terminator); // FIXME: should not be more than one year in the future
			}
		}

		if(hasContent) {
			if(responseContentType !is null) {
				buffer.add("Content-Type: ", responseContentType, terminator);
			} else
				buffer.add("Content-Type: text/html; charset=utf-8", terminator);
		}

		if(hasContent && gzipResponse && acceptsGzip && isAll) { // FIXME: isAll really shouldn't be necessary
			buffer.add("Content-Encoding: gzip", terminator);
		}


		if(!isAll) {
			if(nph && !http10) {
				if(hasContent)
					buffer.add("Transfer-Encoding: chunked", terminator);
				responseChunked = true;
			}
		} else if(hasContent) {
			buffer.add("Content-Length: ");
			buffer.add(t.length);
			buffer.add(terminator);
			if(nph && keepAliveRequested) {
				buffer.add("Connection: Keep-Alive", terminator);
			}
		}

		websocket:

		foreach(hd; customHeaders)
			buffer.add(hd, terminator);

		// FIXME: what about duplicated headers?

		// end of header indicator
		buffer.add(terminator);

		outputtedResponseData = true;
	}

	/// Writes the data to the output, flushing headers if they have not yet been sent.
	void write(const(void)[] t, bool isAll = false, bool maybeAutoClose = true) {
		assert(!closed, "Output has already been closed");

		StackBuffer buffer = StackBuffer(0);

		if(gzipResponse && acceptsGzip && isAll) { // FIXME: isAll really shouldn't be necessary
			// actually gzip the data here

			auto c = new Compress(HeaderFormat.gzip); // want gzip

			auto data = c.compress(t);
			data ~= c.flush();

			// std.file.write("/tmp/last-item", data);

			t = data;
		}

		if(!outputtedResponseData && (!autoBuffer || isAll)) {
			prepHeaders(t, isAll, &buffer);
		}

		if(requestMethod != RequestMethod.HEAD && t.length > 0) {
			if (autoBuffer && !isAll) {
				outputBuffer ~= cast(ubyte[]) t;
			}
			if(!autoBuffer || isAll) {
				if(rawDataOutput !is null)
					if(nph && responseChunked) {
						//rawDataOutput(makeChunk(cast(const(ubyte)[]) t));
						// we're making the chunk here instead of in a function
						// to avoid unneeded gc pressure
						buffer.add(toHex(t.length));
						buffer.add("\r\n");
						buffer.add(cast(char[]) t, "\r\n");
					} else {
						buffer.add(cast(char[]) t);
					}
				else
					buffer.add(cast(char[]) t);
			}
		}

		if(rawDataOutput !is null)
			rawDataOutput(cast(const(ubyte)[]) buffer.get());
		else
			stdout.rawWrite(buffer.get());

		if(maybeAutoClose && isAll)
			close(); // if you say it is all, that means we're definitely done
				// maybeAutoClose can be false though to avoid this (important if you call from inside close()!
	}

	/++
		Convenience method to set content type to json and write the string as the complete response.

		History:
			Added January 16, 2020
	+/
	void writeJson(string json) {
		this.setResponseContentType("application/json");
		this.write(json, true);
	}

	/// Flushes the pending buffer, leaving the connection open so you can send more.
	void flush() {
		if(rawDataOutput is null)
			stdout.flush();
		else if(flushDelegate !is null)
			flushDelegate();
	}

	version(autoBuffer)
		bool autoBuffer = true;
	else
		bool autoBuffer = false;
	ubyte[] outputBuffer;

	/// Flushes the buffers to the network, signifying that you are done.
	/// You should always call this explicitly when you are done outputting data.
	void close() {
		if(closed)
			return; // don't double close

		if(!outputtedResponseData)
			write("", true, false);

		// writing auto buffered data
		if(requestMethod != RequestMethod.HEAD && autoBuffer) {
			if(!nph)
				stdout.rawWrite(outputBuffer);
			else
				write(outputBuffer, true, false); // tell it this is everything
		}

		// closing the last chunk...
		if(requestMethod != RequestMethod.HEAD && nph && rawDataOutput !is null && responseChunked)
			rawDataOutput(cast(const(ubyte)[]) "0\r\n\r\n");

		if(flushDelegate)
			flushDelegate();

		closed = true;
	}

	// Closes without doing anything, shouldn't be used often
	void rawClose() {
		closed = true;
	}

	/++
		Gets a request variable as a specific type, or the default value of it isn't there
		or isn't convertible to the request type.

		Checks both GET and POST variables, preferring the POST variable, if available.

		A nice trick is using the default value to choose the type:

		---
			/*
				The return value will match the type of the default.
				Here, I gave 10 as a default, so the return value will
				be an int.

				If the user-supplied value cannot be converted to the
				requested type, you will get the default value back.
			*/
			int a = cgi.request("number", 10);

			if(cgi.get["number"] == "11")
				assert(a == 11); // conversion succeeds

			if("number" !in cgi.get)
				assert(a == 10); // no value means you can't convert - give the default

			if(cgi.get["number"] == "twelve")
				assert(a == 10); // conversion from string to int would fail, so we get the default
		---

		You can use an enum as an easy whitelist, too:

		---
			enum Operations {
				add, remove, query
			}

			auto op = cgi.request("op", Operations.query);

			if(cgi.get["op"] == "add")
				assert(op == Operations.add);
			if(cgi.get["op"] == "remove")
				assert(op == Operations.remove);
			if(cgi.get["op"] == "query")
				assert(op == Operations.query);

			if(cgi.get["op"] == "random string")
				assert(op == Operations.query); // the value can't be converted to the enum, so we get the default
		---
	+/
	T request(T = string)(in string name, in T def = T.init) const nothrow {
		try {
			return
				(name in post) ? to!T(post[name]) :
				(name in get)  ? to!T(get[name]) :
				def;
		} catch(Exception e) { return def; }
	}

	/// Is the output already closed?
	bool isClosed() const {
		return closed;
	}

	private SessionObject commandLineSessionObject;

	/++
		Gets a session object associated with the `cgi` request. You can use different type throughout your application.
	+/
	Session!Data getSessionObject(Data)() {
		if(testInProcess !is null) {
			// test mode
			auto obj = testInProcess.getSessionOverride(typeid(typeof(return)));
			if(obj !is null)
				return cast(typeof(return)) obj;
			else {
				auto o = new MockSession!Data();
				testInProcess.setSessionOverride(typeid(typeof(return)), o);
				return o;
			}
		} else {
			// FIXME: the changes are not printed out at the end!
			if(_commandLineSession !is null) {
				if(commandLineSessionObject is null) {
					auto clso = new MockSession!Data();
					commandLineSessionObject = clso;


					foreach(memberName; __traits(allMembers, Data)) {
						if(auto str = memberName in _commandLineSession)
							__traits(getMember, clso.store_, memberName) = to!(typeof(__traits(getMember, Data, memberName)))(*str);
					}
				}

				return cast(typeof(return)) commandLineSessionObject;
			}

			// normal operation
			return new BasicDataServerSession!Data(this);
		}
	}

	// if it is in test mode; triggers mock sessions. Used by CgiTester
	private CgiTester testInProcess;

	/* Hooks for redirecting input and output */
	private void delegate(const(ubyte)[]) rawDataOutput = null;
	private void delegate() flushDelegate = null;

	/* This info is used when handling a more raw HTTP protocol */
	private bool nph;
	private bool http10;
	private bool closed;
	private bool responseChunked = false;

	version(preserveData) // note: this can eat lots of memory; don't use unless you're sure you need it.
	immutable(ubyte)[] originalPostData;

	/++
		This holds the posted body data if it has not been parsed into [post] and [postArray].

		It is intended to be used for JSON and XML request content types, but also may be used
		for other content types your application can handle. But it will NOT be populated
		for content types application/x-www-form-urlencoded or multipart/form-data, since those are
		parsed into the post and postArray members.

		Remember that anything beyond your `maxContentLength` param when setting up [GenericMain], etc.,
		will be discarded to the client with an error. This helps keep this array from being exploded in size
		and consuming all your server's memory (though it may still be possible to eat excess ram from a concurrent
		client in certain build modes.)

		History:
			Added January 5, 2021
			Documented February 21, 2023 (dub v11.0)
	+/
	public immutable string postBody;
	alias postJson = postBody; // old name

	/++
		The content type header of the request. The [postBody] member may hold the actual data (see [postBody] for details).

		History:
			Added January 26, 2024 (dub v11.4)
	+/
	public immutable string requestContentType;

	/* Internal state flags */
	private bool outputtedResponseData;
	private bool noCache = true;

	const(string[string]) environmentVariables;

	/** What follows is data gotten from the HTTP request. It is all fully immutable,
	    partially because it logically is (your code doesn't change what the user requested...)
	    and partially because I hate how bad programs in PHP change those superglobals to do
	    all kinds of hard to follow ugliness. I don't want that to ever happen in D.

	    For some of these, you'll want to refer to the http or cgi specs for more details.
	*/
	immutable(string[string]) requestHeaders; /// All the raw headers in the request as name/value pairs. The name is stored as all lower case, but otherwise the same as it is in HTTP; words separated by dashes. For example, "cookie" or "accept-encoding". Many HTTP headers have specialized variables below for more convenience and static name checking; you should generally try to use them.

	immutable(char[]) host; 	/// The hostname in the request. If one program serves multiple domains, you can use this to differentiate between them.
	immutable(char[]) origin; 	/// The origin header in the request, if present. Some HTML5 cross-domain apis set this and you should check it on those cross domain requests and websockets.
	immutable(char[]) userAgent; 	/// The browser's user-agent string. Can be used to identify the browser.
	immutable(char[]) pathInfo; 	/// This is any stuff sent after your program's name on the url, but before the query string. For example, suppose your program is named "app". If the user goes to site.com/app, pathInfo is empty. But, he can also go to site.com/app/some/sub/path; treating your program like a virtual folder. In this case, pathInfo == "/some/sub/path".
	immutable(char[]) scriptName;   /// The full base path of your program, as seen by the user. If your program is located at site.com/programs/apps, scriptName == "/programs/apps".
	immutable(char[]) scriptFileName;   /// The physical filename of your script
	immutable(char[]) authorization; /// The full authorization string from the header, undigested. Useful for implementing auth schemes such as OAuth 1.0. Note that some web servers do not forward this to the app without taking extra steps. See requireBasicAuth's comment for more info.
	immutable(char[]) accept; 	/// The HTTP accept header is the user agent telling what content types it is willing to accept. This is often */*; they accept everything, so it's not terribly useful. (The similar sounding Accept-Encoding header is handled automatically for chunking and gzipping. Simply set gzipResponse = true and cgi.d handles the details, zipping if the user's browser is willing to accept it.)
	immutable(char[]) lastEventId; 	/// The HTML 5 draft includes an EventSource() object that connects to the server, and remains open to take a stream of events. My arsd.rtud module can help with the server side part of that. The Last-Event-Id http header is defined in the draft to help handle loss of connection. When the browser reconnects to you, it sets this header to the last event id it saw, so you can catch it up. This member has the contents of that header.

	immutable(RequestMethod) requestMethod; /// The HTTP request verb: GET, POST, etc. It is represented as an enum in cgi.d (which, like many enums, you can convert back to string with std.conv.to()). A HTTP GET is supposed to, according to the spec, not have side effects; a user can GET something over and over again and always have the same result. On all requests, the get[] and getArray[] members may be filled in. The post[] and postArray[] members are only filled in on POST methods.
	immutable(char[]) queryString; 	/// The unparsed content of the request query string - the stuff after the ? in your URL. See get[] and getArray[] for a parse view of it. Sometimes, the unparsed string is useful though if you want a custom format of data up there (probably not a good idea, unless it is really simple, like "?username" perhaps.)
	immutable(char[]) cookie; 	/// The unparsed content of the Cookie: header in the request. See also the cookies[string] member for a parsed view of the data.
	/** The Referer header from the request. (It is misspelled in the HTTP spec, and thus the actual request and cgi specs too, but I spelled the word correctly here because that's sane. The spec's misspelling is an implementation detail.) It contains the site url that referred the user to your program; the site that linked to you, or if you're serving images, the site that has you as an image. Also, if you're in an iframe, the referrer is the site that is framing you.

	Important note: if the user copy/pastes your url, this is blank, and, just like with all other user data, their browsers can also lie to you. Don't rely on it for real security.
	*/
	immutable(char[]) referrer;
	immutable(char[]) requestUri; 	/// The full url if the current request, excluding the protocol and host. requestUri == scriptName ~ pathInfo ~ (queryString.length ? "?" ~ queryString : "");

	immutable(char[]) remoteAddress; /// The IP address of the user, as we see it. (Might not match the IP of the user's computer due to things like proxies and NAT.)

	immutable bool https; 	/// Was the request encrypted via https?
	immutable int port; 	/// On what TCP port number did the server receive the request?

	/** Here come the parsed request variables - the things that come close to PHP's _GET, _POST, etc. superglobals in content. */

	immutable(string[string]) get; 	/// The data from your query string in the url, only showing the last string of each name. If you want to handle multiple values with the same name, use getArray. This only works right if the query string is x-www-form-urlencoded; the default you see on the web with name=value pairs separated by the & character.
	immutable(string[string]) post; /// The data from the request's body, on POST requests. Also PUT, QUERY, and PATCH requests. It parses application/x-www-form-urlencoded data (used by most web requests, including typical forms), and multipart/form-data requests (used by file uploads on web forms) into the same container, so you can always access them the same way. It makes no attempt to parse other content types. If you want to accept an XML Post body (for a web api perhaps), you'll need to handle the raw data yourself.
	immutable(string[string]) cookies; /// Separates out the cookie header into individual name/value pairs (which is how you set them!)

	/// added later
	alias query = get;

	/**
		Represents user uploaded files.

		When making a file upload form, be sure to follow the standard: set method="POST" and enctype="multipart/form-data" in your html <form> tag attributes. The key into this array is the name attribute on your input tag, just like with other post variables. See the comments on the UploadedFile struct for more information about the data inside, including important notes on max size and content location.
	*/
	immutable(UploadedFile[][string]) filesArray;
	immutable(UploadedFile[string]) files;

	/// Use these if you expect multiple items submitted with the same name. btw, assert(get[name] is getArray[name][$-1); should pass. Same for post and cookies.
	/// the order of the arrays is the order the data arrives
	immutable(string[][string]) getArray; /// like get, but an array of values per name
	immutable(string[][string]) postArray; /// ditto for post
	immutable(string[][string]) cookiesArray; /// ditto for cookies

	private string[string] _commandLineSession;

	// convenience function for appending to a uri without extra ?
	// matches the name and effect of javascript's location.search property
	string search() const {
		if(queryString.length)
			return "?" ~ queryString;
		return "";
	}

	// FIXME: what about multiple files with the same name?
  private:
	//RequestMethod _requestMethod;
}

/// use this for testing or other isolated things when you want it to be no-ops
Cgi dummyCgi(Cgi.RequestMethod method = Cgi.RequestMethod.GET, string url = null, in ubyte[] data = null, void delegate(const(ubyte)[]) outputSink = null) {
	// we want to ignore, not use stdout
	if(outputSink is null)
		outputSink = delegate void(const(ubyte)[]) { };

	string[string] env;
	env["REQUEST_METHOD"] = to!string(method);
	env["CONTENT_LENGTH"] = to!string(data.length);

	auto cgi = new Cgi(
		0,
		env,
		{ return data; },
		outputSink,
		null);

	return cgi;
}

/++
	A helper test class for request handler unittests. This works through cgi.d's command line ([RequestServer.trySimulatedRequest]) parser rather than through a network connection.


	You can test your program in several layers. At the top is actually starting a server and opening it in your browser (or whatever), just like a real user would. At the bottom, you can try to unittest your individual functions. This class gives you something in the middle.
+/
class CgiTester {
	private {
		SessionObject[TypeInfo] mockSessions;
		SessionObject getSessionOverride(TypeInfo ti) {
			if(auto o = ti in mockSessions)
				return *o;
			else
				return null;
		}
		void setSessionOverride(TypeInfo ti, SessionObject so) {
			mockSessions[ti] = so;
		}
	}

	/++
		Gets (and creates if necessary) a mock session object for this test. Note
		it will be the same one used for any test operations through this CgiTester instance.
	+/
	Session!Data getSessionObject(Data)() {
		auto obj = getSessionOverride(typeid(typeof(return)));
		if(obj !is null)
			return cast(typeof(return)) obj;
		else {
			auto o = new MockSession!Data();
			setSessionOverride(typeid(typeof(return)), o);
			return o;
		}
	}

	/++
		Pass a reference to your request handler when creating the tester. Optionally, pass a `corsOrigin` if you want the requests to simulate browser cross-origin request sharing.

		Parameters:

			requestHandler = pointer to the low-level request handler. If you are using [DispatcherMain], you can pass a pointer to the default with `&handler` so long as you are in the same module as the mixin.

			corsOrigin = a simulated cors origin, in a format like `"http://localhost:3333"`. Set to `null` if you don't want to simulate CORS at all. Note you can set the string `"null"` if you want to simulate a cors request from a null origin (this is what browsers do if a data uri tries to fetch, for example).

		Bugs:
			My CORS thing might not follow the rules perfectly, I suggest you still do end-to-end testing in a real browser too, and use this just as a fail-fast test of basic functionality.
	+/
	this(void function(Cgi) requestHandler, string corsOrigin = null) {
		this.requestHandler = requestHandler;
		this.corsOrigin = corsOrigin;
	}

	/++
		You can check response information with these methods after you call the request handler.
	+/
	struct Response {
		int code;
		string[string] headers;
		string responseText;
		ubyte[] responseBody;
	}

	/++
		Executes a test request on your request handler, and returns the response.

		Params:
			url = The URL to test. Should be an absolute path, but excluding domain. e.g. `"/test"`.
			args = additional arguments. Same format as cgi's command line handler.
	+/
	Response GET(string url, string[] args = null) {
		return executeTest("GET", url, args);
	}
	/// ditto
	Response POST(string url, string[] args = null) {
		return executeTest("POST", url, args);
	}
	/// ditto
	Response OPTIONS(string url, string[] args = null) {
		return executeTest("OPTIONS", url, args);
	}
	/// ditto
	Response PUT(string url, string[] args = null) {
		return executeTest("PUT", url, args);
	}
	/// ditto
	Response PATCH(string url, string[] args = null) {
		return executeTest("PATCH", url, args);
	}
	/// ditto
	Response DELETE(string url, string[] args = null) {
		return executeTest("DELETE", url, args);
	}
	/// ditto
	Response HEAD(string url, string[] args = null) {
		return executeTest("HEAD", url, args);
	}
	/// ditto
	Response QUERY(string url, string[] args = null) {
		return executeTest("QUERY", url, args);
	}

	/// ditto
	Response executeTest(string method, string url, string[] args) {
		ubyte[] outputtedRawData;
		void outputSink(const(ubyte)[] data) {
			outputtedRawData ~= data;
		}
		if(corsOrigin)
			args ~= ["--header", "Origin: " ~ corsOrigin];
		auto cgi = new Cgi(["test", method, url] ~ args, &outputSink);
		cgi.testInProcess = this;
		scope(exit) cgi.dispose();

		requestHandler(cgi);

		cgi.close();

		Response response;

		if(outputtedRawData.length) {
			enum LINE = "\r\n";

			auto idx = outputtedRawData.locationOf(LINE ~ LINE);
			assert(idx != -1, to!string(outputtedRawData));
			auto headers = cast(string) outputtedRawData[0 .. idx];
			response.code = 200;
			while(headers.length) {
				auto i = headers.locationOf(LINE);
				if(i == -1) i = cast(int) headers.length;

				auto header = headers[0 .. i];

				auto c = header.locationOf(":");
				if(c != -1) {
					auto name = header[0 .. c];
					auto value = header[c + 2 ..$];

					if(name == "Status")
						response.code = value[0 .. value.locationOf(" ")].to!int;

					response.headers[name] = value;
				} else {
					assert(0);
				}

				if(i != headers.length)
					i += 2;
				headers = headers[i .. $];
			}
			response.responseBody = outputtedRawData[idx + 4 .. $];
			response.responseText = cast(string) response.responseBody;
		}

		return response;
	}

	private void function(Cgi) requestHandler;
	private string corsOrigin;
}


// should this be a separate module? Probably, but that's a hassle.

/// breaks down a url encoded string
string[][string] decodeVariables(string data, string separator = "&", string[]* namesInOrder = null, string[]* valuesInOrder = null) {
	auto vars = data.split(separator);
	string[][string] _get;
	foreach(var; vars) {
		auto equal = var.indexOf("=");
		string name;
		string value;
		if(equal == -1) {
			name = decodeUriComponent(var);
			value = "";
		} else {
			//_get[decodeUriComponent(var[0..equal])] ~= decodeUriComponent(var[equal + 1 .. $].replace("+", " "));
			// stupid + -> space conversion.
			name = decodeUriComponent(var[0..equal].replace("+", " "));
			value = decodeUriComponent(var[equal + 1 .. $].replace("+", " "));
		}

		_get[name] ~= value;
		if(namesInOrder)
			(*namesInOrder) ~= name;
		if(valuesInOrder)
			(*valuesInOrder) ~= value;
	}
	return _get;
}

// http helper functions

// for chunked responses (which embedded http does whenever possible)
version(none) // this is moved up above to avoid making a copy of the data
const(ubyte)[] makeChunk(const(ubyte)[] data) {
	const(ubyte)[] ret;

	ret = cast(const(ubyte)[]) toHex(data.length);
	ret ~= cast(const(ubyte)[]) "\r\n";
	ret ~= data;
	ret ~= cast(const(ubyte)[]) "\r\n";

	return ret;
}

string toHex(long num) {
	string ret;
	while(num) {
		int v = num % 16;
		num /= 16;
		char d = cast(char) ((v < 10) ? v + '0' : (v-10) + 'a');
		ret ~= d;
	}

	return to!string(array(ret.retro));
}

// the generic mixins

/++
	Use this instead of writing your own main

	It ultimately calls [cgiMainImpl] which creates a [RequestServer] for you.
+/
mixin template GenericMain(alias fun, long maxContentLength = defaultMaxContentLength) {
	mixin CustomCgiMain!(Cgi, fun, maxContentLength);
}

/++
	Boilerplate mixin for a main function that uses the [dispatcher] function.

	You can send `typeof(null)` as the `Presenter` argument to use a generic one.

	History:
		Added July 9, 2021
+/
mixin template DispatcherMain(Presenter, DispatcherArgs...) {
	/// forwards to [CustomCgiDispatcherMain] with default args
	mixin CustomCgiDispatcherMain!(Cgi, defaultMaxContentLength, Presenter, DispatcherArgs);
}

/// ditto
mixin template DispatcherMain(DispatcherArgs...) if(!is(DispatcherArgs[0] : WebPresenter!T, T)) {
	class GenericPresenter : WebPresenter!GenericPresenter {}
	mixin DispatcherMain!(GenericPresenter, DispatcherArgs);
}

/++
	Allows for a generic [DispatcherMain] with custom arguments. Note you can use [defaultMaxContentLength] as the second argument if you like.

	History:
		Added May 13, 2023 (dub v11.0)
+/
mixin template CustomCgiDispatcherMain(CustomCgi, size_t maxContentLength, Presenter, DispatcherArgs...) {
	/++
		Handler to the generated presenter you can use from your objects, etc.
	+/
	Presenter activePresenter;

	/++
		Request handler that creates the presenter then forwards to the [dispatcher] function.
		Renders 404 if the dispatcher did not handle the request.

		Will automatically serve the presenter.style and presenter.script as "style.css" and "script.js"
	+/
	void handler(Cgi cgi) {
		auto presenter = new Presenter;
		activePresenter = presenter;
		scope(exit) activePresenter = null;

		if(cgi.pathInfo.length == 0) {
			cgi.setResponseLocation(cgi.scriptName ~ "/");
			return;
		}

		if(cgi.dispatcher!DispatcherArgs(presenter))
			return;

		switch(cgi.pathInfo) {
			case "/style.css":
				presenter.serveStyleCss(cgi);
			break;
			case "/style.css.map":
				presenter.serveStyleCssMap(cgi);
			break;
			case "/script.js":
				presenter.serveScriptJs(cgi);
			break;
			case "/script.js.map":
				presenter.serveScriptJsMap(cgi);
			break;
			default:
				presenter.renderBasicError(cgi, 404);
		}
	}
	mixin CustomCgiMain!(CustomCgi, handler, maxContentLength);
}

/// ditto
mixin template CustomCgiDispatcherMain(CustomCgi, size_t maxContentLength, DispatcherArgs...) if(!is(DispatcherArgs[0] : WebPresenter!T, T)) {
	class GenericPresenter : WebPresenter!GenericPresenter {}
	mixin CustomCgiDispatcherMain!(CustomCgi, maxContentLength, GenericPresenter, DispatcherArgs);

}

/++
	Do not think of URLs as strings with placeholders. Instead, remember that they were originally based on the same idea is a filesystem: a hierarchy. Just as full filenames, such as `/home/me/dir/file.txt`, have segments, separated by `/`es, that we can classify as a filename, reached through a path of directories, from a root (or drive), a url also has segments, separated by `/`es, that lead to a resource through a particular path.

	cgi.d's dispatcher represents the path as [WebObject]s and the resources as a particular method on the matched object. Similar to how a filesystem can have different drive letters or mount points, the cgi.d dispatcher lets you define original path segments leading to a particular root object for that prefix.

	Web resources frequently are grouped by id in a path and here, we will again represent these as a path segment passed to an object.

	class ChatRoom : ApiObject {
		this(string id) {}
	}

	dispatcher!(
		"/room/".serveApi!ChatRoom
	);

	Given that code, `/room/:id` represents a particular instance of the `ChatRoom` class. The requested id is passed to the constructor for you to create or fetch that instance, or to throw an exception if this is impossible.

	After you have an instance, the rest of the url is used to refer to a specific resource (a method) on that object instance. Therefore, `GET /room/1/details` will first construct `new ChatRoom("1")` then look for the method matching `Cgi.RequestMethod.GET` and `UrlName("details")`. If this can be found, it will call that method.

	There are three general types of methods: ones that return `void`, ones that return `ApiObject` instances, and ones that return anything else.

	If you return `void`, the library assumes you are taking over responsibility for handling the request and leave the rest to you. If you do nothing else, it will return HTTP `204 No Content`, but if you call `cgi.write`, `cgi.setResponseStatus`, or most other methods, it will step aside and trust you know what you're doing.

	If you return some subtype of `ApiObject`, it treats your method as a subresource that continues to consume the provided url in search of the final method. Think of this as being a subdirectory in the filesystem. Your method is treated like a factory function and thus follows the same rules as object constructors - if you take a `string`, it will consume a url path segment and pass that to you as the id of the subobject. Whether you take a string or not, the next segment off the url will be tested against the object you returned.

	A factory function, like an object constructor, should not do anything except create the in-memory object and possibly set response headers, and/or throw a constructor. Remember, it can be called not just on POST, but also GET, OPTIONS, etc., so it needs to be compatible with all those idempotency rules.

	If you return any other type of data, the dispatcher will do its best to fill in its arguments from the query string or request body, then call your method. The data you return will be passed to the `Presenter` for presentation to the client. This typically means it will be serialized into html or json.
+/

version(on_adrs_computer)
unittest {
	static class A : WebObject {
		this(Cgi cgi) {
			cgi.header("X-Object-A: constructed");
		}

		int foo() { return 0; }

		// implicitly GET
		void test() {

		}

		@(Cgi.RequestMethod.OPTIONS)
		void test(Cgi cgi) {
			cgi.header("X-Method-Called: test");
		}

		void overloaded(Cgi cgi) {
			cgi.header("X-Method-Called: overloaded GET");
		}
	}

	static class B : WebObject {
		this(Cgi cgi) {
			cgi.header("X-Object-B: constructed");
		}

		int foo() { return 1; } // the top one actually shadows this one entirely given the dispatcher definition since it is first seen, first matched

		@(Cgi.RequestMethod.POST)
		void overloaded(Cgi cgi) {
			cgi.header("X-Method-Called: overloaded POST");
		}
	}

	static class C : WebObject {
		@UrlName("")
		string getid() { return this.id; }

		string id;
		this(string id) {
			this.id = id;
		}
	}

	static void handler(Cgi cgi) {
		if(!cgi.dispatcher!(
			"/".serveApi!A,
			"/".serveApi!B,
			"/need_string/".serveApi!C,
		))
			cgi.setResponseStatus("404 Not Found");
	}

	auto tester = new CgiTester(&handler);

	// first rule is to construct the first object that matches any requestMethod, but don't call the method
	{
		auto r = tester.OPTIONS("/foo");
		assert(r.headers["X-Object-A"] == "constructed");
		assert("X-Object-B" !in r.headers); // it stops on the first hit
		assert(r.responseText.length == 0); // and it never called the method
	}

	// second rule is if there is an OPTIONS explicit method on an object, it gets called preferentially *among methods on that object*
	// if they are on separate objects, it still just takes the first one.
	{
		auto r = tester.OPTIONS("/test");
		assert(r.headers["X-Object-A"] == "constructed");
		assert(r.headers["X-Method-Called"] == "test");
	}

	// third rule is if it is a preflight CORS request with Access-Control-Request-Method, it will only match
	// the method from that header unless there is an OPTIONS handler, which still gets preferential treatment
	{
		auto r = tester.OPTIONS("/test", ["--header", "Access-Control-Request-Method: GET"]);
		assert(r.headers["X-Object-A"] == "constructed");
		assert(r.headers["X-Method-Called"] == "test"); // still called that explicit options method!
	}
	{
		auto r = tester.POST("/overloaded");
		assert("X-Object-A" ! in r.headers); // class A not matched for POST
		assert(r.headers["X-Object-B"] == "constructed"); // but it did match object B
		assert(r.headers["X-Method-Called"] == "overloaded POST"); // and it does call that method
	}
	{
		auto r = tester.GET("/overloaded");
		assert(r.headers["X-Object-A"] == "constructed"); // GET matches class A
		assert("X-Object-B" ! in r.headers); // class B not matched for POST
		assert(r.headers["X-Method-Called"] == "overloaded GET"); // and it does call that method
	}
	{
		auto r = tester.OPTIONS("/overloaded", ["--header", "Access-Control-Request-Method: POST"]);
		assert("X-Object-A" ! in r.headers); // it skipped class A because it only has a GET handler, and thus did not match
		assert(r.headers["X-Object-B"] == "constructed"); // but it did match object B
		assert("X-Method-Called" !in r.headers); // but it did NOT actually call the method, since it is still an OPTIONS request
	}

	// objects with a string param to the constructor consume a section from the url and that should be supported by all these things
	// FIXME: what about a "remainder of path" thing???? i think that's what like handleWith or something does but i don't even recall
	{
		assert(tester.GET("/need_string").code == 404); // doesn't match the prefix here, but if this were a sub-object it might call a factory function with a null id
		assert(tester.GET("/need_string/").code == 404); // this will give it a blank id then try to call the null urlname function
		assert(tester.GET("/need_string//").code == 200); // this will give it a blank id then try to call the empty urlname function

		assert(tester.GET("/need_string/foo").code == 404); // since UrlName("") was there, as opposed to UrlName(null), there needs to be a trailing slash

		auto r = tester.GET("/need_string/foo/");
		assert(r.code == 200);
		assert(r.responseText == `"foo"`); // json encoded id from the path segment
	}
}

version(on_adrs_computer)
unittest {
	// test factory functions with and without arguments for consuming things
	// and check the trailing slash behavior
}

/++
	This can be called from a traditional handler or an object constructor in a dispatcher object. When called there, it will automatically apply to any request method.

	It should NOT be called from a method in a dispatcher object though, because the preflight OPTIONS requests will not call methods.

	Parameters:
		cgi = the Cgi object representing this http connection

		isOriginAllowed = a callback function to validate a requested origin. It should return `true` if you want to allow it, `false` otherwise. Might be as simple as `(origin) => origin == "https://yourthing.com"`.

		allowMethods = list of additional HTTP methods to allow. Note that GET, POST, and HEAD are always allowed by spec, regardless of what you list here. See https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/Access-Control-Allow-Methods

		allowHeaders = the list of http request headers to allow. Note that Content-Type must be listed here if you want to send anything other than normal urlencoded or formdata bodies, but is not necessary if you stick to what a standard html form can do. This is required if Access-Control-Request-Headers was present. See: https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/Access-Control-Allow-Headers

		exposeHeaders = the list of additional response headers to expose to JavaScript. See https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/Access-Control-Expose-Headers

		allowCredentials = whether the browser should include cookies, client certs, basic authorization headers, etc. like it would in a standard html form submission in this request. Note if you want to include a bearer token authorization header, you do NOT need this to be true, but you DO have to set "Authorization" in `allowHeaders`. See https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/Access-Control-Allow-Credentials

	Returns:
		true if it did anything

	History:
		Added December 4, 2026
+/
bool applyCors(Cgi cgi, scope bool delegate(string origin) isOriginAllowed, scope string[] allowMethods = null, scope string[] allowHeaders = null, scope string[] exposeHeaders = null, bool allowCredentials = false, int maxAgeInSeconds = 5) {
	// request should include Origin if it is CORS
	// the request can also include `Access-Control-Request-Method` and `Access-Control-Request-Headers` in the preflight OPTIONS

	// access control allow headers should be set on the main request, not just the OPTIONS
	// including:

	// Access-Control-Allow-Credentials
	// Access-Control-Max-Age
	// Access-Control-Allow-Headers
	// Access-Control-Allow-Methods
	// Access-Control-Allow-Origin
	// Access-Control-Expose-Headers

	// if you allow credentials you must not use * wildcards.

	void addHeader(string name, scope string[] content) {
		StackBuffer b;
		b.add(name);
		b.add(": ");
		foreach(idx, item; content) {
			if(idx)
				b.add(",");
			b.add(item);
		}
		cgi.header(b.get.idup);
	}

	if(isOriginAllowed(cgi.origin)) {
		if(allowCredentials)
			cgi.header("Access-Control-Allow-Credentials: true");
		cgi.header("Access-Control-Max-Age: " ~ to!string(maxAgeInSeconds));
		cgi.header("Access-Control-Allow-Origin: " ~ cgi.origin);
		if(allowMethods.length)
			addHeader("Access-Control-Allow-Methods", allowMethods);
		if(allowHeaders.length)
			addHeader("Access-Control-Allow-Headers", allowHeaders);
		if(exposeHeaders.length)
			addHeader("Access-Control-Expose-Headers", exposeHeaders);
		cgi.header("Vary: Origin");
	}

	return false;
}

private string simpleHtmlEncode(string s) {
	return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\n", "<br />\n");
}

string messageFromException(Throwable t) {
	string message;
	if(t !is null) {
		debug message = t.toString();
		else  message = "An unexpected error has occurred.";
	} else {
		message = "Unknown error";
	}
	return message;
}

string plainHttpError(bool isCgi, string type, Throwable t) {
	auto message = messageFromException(t);
	message = simpleHtmlEncode(message);

	return format("%s %s\r\nContent-Length: %s\r\nConnection: close\r\n\r\n%s",
		isCgi ? "Status:" : "HTTP/1.1",
		type, message.length, message);
}

// returns true if we were able to recover reasonably
bool handleException(Cgi cgi, Throwable t) {
	if(cgi.isClosed) {
		// if the channel has been explicitly closed, we can't handle it here
		return true;
	}

	if(cgi.outputtedResponseData) {
		// the headers are sent, but the channel is open... since it closes if all was sent, we can append an error message here.
		return false; // but I don't want to, since I don't know what condition the output is in; I don't want to inject something (nor check the content-type for that matter. So we say it was not a clean handling.
	} else {
		// no headers are sent, we can send a full blown error and recover
		cgi.setCache(false);
		cgi.setResponseContentType("text/html");
		cgi.setResponseLocation(null); // cancel the redirect
		cgi.setResponseStatus("500 Internal Server Error");
		cgi.write(simpleHtmlEncode(messageFromException(t)));
		cgi.close();
		return true;
	}
}

bool isCgiRequestMethod(string s) {
	s = s.toUpper();
	if(s == "COMMANDLINE")
		return true;
	foreach(member; __traits(allMembers, Cgi.RequestMethod))
		if(s == member)
			return true;
	return false;
}

/// If you want to use a subclass of Cgi with generic main, use this mixin.
mixin template CustomCgiMain(CustomCgi, alias fun, long maxContentLength = defaultMaxContentLength) if(is(CustomCgi : Cgi)) {
	// kinda hacky - the T... is passed to Cgi's constructor in standard cgi mode, and ignored elsewhere
	void main(string[] args) {
		cgiMainImpl!(fun, CustomCgi, maxContentLength)(args);
	}
}

version(embedded_httpd_processes)
	__gshared int processPoolSize = 8;

// Returns true if run. You should exit the program after that.
bool tryAddonServers(string[] args) {
	if(args.length > 1) {
		// run the special separate processes if needed
		switch(args[1]) {
			case "--websocket-server":
				version(with_addon_servers)
					websocketServers[args[2]](args[3 .. $]);
				else
					printf("Add-on servers not compiled in.\n");
				return true;
			case "--websocket-servers":
				import core.demangle;
				version(with_addon_servers_connections)
				foreach(k, v; websocketServers)
					writeln(k, "\t", demangle(k));
				return true;
			case "--session-server":
				version(with_addon_servers)
					runSessionServer();
				else
					printf("Add-on servers not compiled in.\n");
				return true;
			case "--event-server":
				version(with_addon_servers)
					runEventServer();
				else
					printf("Add-on servers not compiled in.\n");
				return true;
			case "--timer-server":
				version(with_addon_servers)
					runTimerServer();
				else
					printf("Add-on servers not compiled in.\n");
				return true;
			case "--timed-jobs":
				import core.demangle;
				version(with_addon_servers_connections)
				foreach(k, v; scheduledJobHandlers)
					writeln(k, "\t", demangle(k));
				return true;
			case "--timed-job":
				scheduledJobHandlers[args[2]](args[3 .. $]);
				return true;
			case "--d-bindings":
				printBindings("d");
				return true;
			case "--ts-bindings":
				printBindings("ts");
				return true;
			case "--js-bindings":
				printBindings("js");
				return true;
			default:
				// intentionally blank - do nothing and carry on to run normally
		}
	}
	return false;
}

/// Tries to simulate a request from the command line. Returns true if it does, false if it didn't find the args.
bool trySimulatedRequest(alias fun, CustomCgi = Cgi)(string[] args) if(is(CustomCgi : Cgi)) {
	// we support command line thing for easy testing everywhere
	// it needs to be called ./app method uri [other args...]
	if(args.length >= 3 && isCgiRequestMethod(args[1])) {
		Cgi cgi = new CustomCgi(args);
		scope(exit) cgi.dispose();
		try {
			fun(cgi);
			cgi.close();
		} catch(AuthorizationRequiredException are) {
			cgi.setResponseStatus("401 Authorization Required");
			cgi.header ("WWW-Authenticate: "~are.type~" realm=\""~are.realm~"\"");
			cgi.close();
		}
		writeln(); // just to put a blank line before the prompt cuz it annoys me
		// FIXME: put in some footers to show what changes happened in the session
		// could make the MockSession be some kind of ReflectableSessionObject or something
		return true;
	}
	return false;
}

/++
	A server control and configuration struct, as a potential alternative to calling [GenericMain] or [cgiMainImpl]. See the source of [cgiMainImpl] for a complete, up-to-date, example of how it is used internally.

	As of version 11 (released August 2023), you can also make things like this:

	---
		// listens on both a unix domain socket called `foo` and on the loopback interfaces port 8080
		RequestServer server = RequestServer(["http://unix:foo", "http://localhost:8080"]);

		// can also:
		// RequestServer server = RequestServer(0); // listen on an OS-provided port on all interfaces

		// NOT IMPLEMENTED YET
		// server.initialize(); // explicit initialization will populate any "any port" things and throw if a bind failed

		foreach(listenSpec; server.listenSpecs) {
			// you can check what it actually bound to here and see your assigned ports
		}

		// NOT IMPLEMENTED YET
		// server.start!handler(); // starts and runs in the arsd.core event loop

		server.serve!handler(); // blocks the thread until the server exits
	---

	History:
		Added Sept 26, 2020 (release version 8.5).

		The `listenSpec` member was added July 31, 2023.
+/
struct RequestServer {
	/++
		Sets the host and port the server will listen on. This is semi-deprecated; the new (as of July 31, 2023) [listenSpec] parameter obsoletes these. You cannot use both together; the listeningHost and listeningPort are ONLY used if listenSpec is null.
	+/
	string listeningHost = defaultListeningHost();
	/// ditto
	ushort listeningPort = defaultListeningPort();

	static struct ListenSpec {
		enum Protocol {
			http,
			https,
			scgi
		}
		Protocol protocol;

		enum AddressType {
			ip,
			unix,
			abstract_
		}
		AddressType addressType;

		string address;
		ushort port;
	}

	/++
		The array of addresses you want to listen on. The format looks like a url but has a few differences.

		This ONLY works on embedded_httpd_threads, embedded_httpd_hybrid, and scgi builds at this time.

		`http://localhost:8080`

		`http://unix:filename/here`

		`scgi://abstract:/name/here`

		`http://[::1]:4444`

		Note that IPv6 addresses must be enclosed in brackets. If you want to listen on an interface called `unix` or `abstract`, contact me, that is not supported but I could add some kind of escape mechanism.

		If you leave off the protocol, it assumes the default based on compile flags. If you only give a number, it is assumed to be a port on any tcp interface.

		`localhost:8080` serves the default protocol.

		`8080` or `:8080` assumes default protocol on localhost.

		The protocols can be `http:`, `https:`, and `scgi:`. Original `cgi` is not supported with this, since it is transactional with a single process.

		Valid hosts are an IPv4 address (with a mandatory port), an IPv6 address (with a mandatory port), just a port alone, `unix:/path/to/unix/socket` (which may be a relative path without a leading slash), or `abstract:/path/to/linux/abstract/namespace`.

		`http://unix:foo` will serve http over the unix domain socket named `foo` in the current working directory.

		$(PITFALL
			If you set this to anything non-null (including a non-null, zero-length array) any `listenSpec` entries, [listeningHost] and [listeningPort] are ignored.
		)

		Bugs:
			The implementation currently ignores the protocol spec in favor of the default compiled in option.

		History:
			Added July 31, 2023 (dub v11.0)
	+/
	string[] listenSpec;

	/++
		Uses a fork() call, if available, to provide additional crash resiliency and possibly improved performance. On the
		other hand, if you fork, you must not assume any memory is shared between requests (you shouldn't be anyway though! But
		if you have to, you probably want to set this to false and use an explicit threaded server with [serveEmbeddedHttp]) and
		[stop] may not work as well.

		History:
			Added August 12, 2022  (dub v10.9). Previously, this was only configurable through the `-version=cgi_no_fork`
			argument to dmd. That version still defines the value of `cgi_use_fork_default`, used to initialize this, for
			compatibility.

			On September 20, 2026 (dub v13.0) the default has changed to always be false and in November 2026, the functionality
			was removed.
	+/
	deprecated("Support for a forking hybrid server has been removed.") bool useFork;

	/++
		Determines the number of worker threads to spawn per process, for server modes that use worker threads. 0 will use a
		default based on the number of cpus modified by the server mode.

		History:
			Added August 12, 2022 (dub v10.9)
	+/
	int numberOfThreads = 0;

	/++
		Creates a server configured to listen to multiple URLs.

		History:
			Added July 31, 2023 (dub v11.0)
	+/
	this(string[] listenTo) {
		this.listenSpec = listenTo;
	}

	/// Creates a server object configured to listen on a single host and port.
	this(string defaultHost, ushort defaultPort) {
		this.listeningHost = defaultHost;
		this.listeningPort = defaultPort;
	}

	/// ditto
	this(ushort defaultPort) {
		listeningPort = defaultPort;
	}

	private void initBeforeListen() {
		this.el = arsd.core.getThisThreadEventLoop();
		version(Windows) {
			if(this.iocp)
				return;
			this.iocp = arsd.core.getTaskRunnerIocp();
			//arsd.core.writeln("initialized ", cast(void*) this.iocp);
		}
	}

	/++
		Reads the command line arguments into the values here.

		Possible arguments are `--listen` (can appear multiple times), `--listening-host`, `--listening-port` (or `--port`), `--uid`, and `--gid`.

		Please note you cannot combine `--listen` with `--listening-host` or `--listening-port` / `--port`. Use one or the other style.
	+/
	void configureFromCommandLine(string[] args) {
		bool portOrHostFound = false;

		bool foundPort = false;
		bool foundHost = false;
		bool foundUid = false;
		bool foundGid = false;
		bool foundListen = false;
		foreach(arg; args) {
			if(foundPort) {
				listeningPort = to!ushort(arg);
				portOrHostFound = true;
				foundPort = false;
				continue;
			}
			if(foundHost) {
				listeningHost = arg;
				portOrHostFound = true;
				foundHost = false;
				continue;
			}
			if(foundUid) {
				privilegesDropToUid = to!uid_t(arg);
				foundUid = false;
				continue;
			}
			if(foundGid) {
				privilegesDropToGid = to!gid_t(arg);
				foundGid = false;
				continue;
			}
			if(foundListen) {
				this.listenSpec ~= arg;
				foundListen = false;
				continue;
			}
			if(arg == "--listening-host" || arg == "-h" || arg == "/listening-host")
				foundHost = true;
			else if(arg == "--port" || arg == "-p" || arg == "/port" || arg == "--listening-port")
				foundPort = true;
			else if(arg == "--uid")
				foundUid = true;
			else if(arg == "--gid")
				foundGid = true;
			else if(arg == "--listen")
				foundListen = true;
		}

		if(portOrHostFound && listenSpec.length) {
			throw new Exception("You passed both a --listening-host or --listening-port and a --listen argument. You should fix your script to ONLY use --listen arguments.");
		}
	}

	version(Windows) {
		private alias uid_t = int;
		private alias gid_t = int;
	}

	/// user (uid) to drop privileges to
	/// 0 … do nothing
	uid_t privilegesDropToUid = 0;
	/// group (gid) to drop privileges to
	/// 0 … do nothing
	gid_t privilegesDropToGid = 0;

	private void dropPrivileges() {
		version(Posix) {
			import core.sys.posix.unistd;

			if (privilegesDropToGid != 0 && setgid(privilegesDropToGid) != 0)
				throw new Exception("Dropping privileges via setgid() failed.");

			if (privilegesDropToUid != 0 && setuid(privilegesDropToUid) != 0)
				throw new Exception("Dropping privileges via setuid() failed.");
		}
		else {
			// FIXME: Windows?
			//pragma(msg, "Dropping privileges is not implemented for this platform");
		}

		// done, set zero
		privilegesDropToGid = 0;
		privilegesDropToUid = 0;
	}

	private bool actuallyUseFiber = true;

	// FIXME: # EPOLLEXCLUSIVE and cloexec everywhere in cgi. ui thread priority in arsd.core

	version(Windows)
		HANDLE hEvent;

	/++
		Serves a single HTTP request on this thread, with an embedded server, then stops. Designed for cases like embedded oauth responders

		History:
			Added Oct 10, 2020. The overload with a `delegate` was added September 26, 2026. The one with an alias param is now discouraged.
			You can migrate code from the old param to the new one in most cases by simply deleting the `!` template instantiation operator,
			see the example.
		Example:

		---
		import arsd.cgi;
		void main() {
			RequestServer server = RequestServer("127.0.0.1", 6789);
			string oauthCode;
			string oauthScope;
			server.serveHttpOnce((cgi) {
				oauthCode = cgi.request("code");
				oauthScope = cgi.request("scope");
				cgi.write("Thank you, please return to the application.\n");
			});
			// use the code and scope given
		}
		---
	+/
	void serveHttpOnce(void delegate(Cgi cgi) handler) {
		actuallyUseFiber = false; scope(exit) actuallyUseFiber = true;

		// FIXME: do something so it works the same way on Windows too
		if(arsd.core.inSchedulableTask) {
			actuallyUseFiber = true;
			version(Windows) {
				assert(hEvent is null);
				hEvent = CreateEvent(null, true, false, null);
			}
		}

		version(Windows)
		scope(exit) {
			if(hEvent)
				CloseHandle(hEvent);
			hEvent = null;
		}

		import std.socket;

		bool tcp;
		void delegate() cleanup;
		auto listener = startListening(null, &this, listeningHost, listeningPort, tcp, cleanup, 1);
		if(actuallyUseFiber)
			listener.blocking = false;
		CgiSocket connection;

		try_again:
		try {
			connection = listener.accept();
			version(Windows)
			if(auto controller = arsd.core.inSchedulableTask) {
				controller.yieldUntilSignaled(hEvent);
				ResetEvent(hEvent);
			}
		}
		catch(SocketAcceptException sae) {
			if(auto controller = arsd.core.inSchedulableTask) {
				version(Posix) {
					controller.yieldUntilReadable(listener.handle);
					goto try_again;
				} else {
					throw sae;
				}
			} else {
				throw sae;
			}
		}
		doThreadHttpConnectionGuts!(Cgi, handler, true)(connection, &this);

		if(cleanup)
			cleanup();
	}

	/// ditto
	deprecated("Pass your handler as a runtime delegate instead. Contact me if you need CustomCgi and maxContentLength.")
	void serveHttpOnce(alias fun, CustomCgi = Cgi, long maxContentLength = defaultMaxContentLength)() {
		actuallyUseFiber = false; scope(exit) actuallyUseFiber = true;
		import std.socket;

		bool tcp;
		void delegate() cleanup;
		auto socket = startListening(null, &this, listeningHost, listeningPort, tcp, cleanup, 1);
		dropPrivileges();
		auto connection = socket.accept();
		doThreadHttpConnectionGuts!(CustomCgi, fun, true)(connection, &this);

		if(cleanup)
			cleanup();
	}

	/+
		FIXME: serveAsync? ListeningConnectionManager.listenAsync? serveHttpOnce async? etc
		multiple request servers?
	+/

	/++
		Starts serving requests according to the current build-time and run-time configuration.
	+/
	void serve(alias fun, CustomCgi = Cgi, long maxContentLength = defaultMaxContentLength)() {
		version(embedded_httpd_processes) {
			serveEmbeddedHttpdProcesses!(fun, CustomCgi)(this);
		} else
		version(embedded_httpd_threads) {
			serveEmbeddedHttp!(fun, CustomCgi, maxContentLength)();
		} else
		version(scgi) {
			serveScgi!(fun, CustomCgi, maxContentLength)();
		} else
		version(fastcgi) {
			serveFastCgi!(fun, CustomCgi, maxContentLength)(this);
		} else
		version(stdio_http) {
			serveSingleHttpConnectionOnStdio!(fun, CustomCgi, maxContentLength)();
		} else
		version(plain_cgi) {
			handleCgiRequest!(fun, CustomCgi, maxContentLength)();
		} else {
			if(this.listenSpec.length) {
				initBeforeListen();
				// FIXME: what about heterogeneous listen specs?
				if(this.listenSpec[0].startsWith("scgi:"))
					serveScgi!(fun, CustomCgi, maxContentLength)();
				else if(this.listenSpec[0].startsWith("fcgi:"))
					serveFastCgi!(fun, CustomCgi, maxContentLength)(this);
				else
					serveEmbeddedHttp!(fun, CustomCgi, maxContentLength)();
			} else {
				import std.process;
				// detect cgi
				if("REQUEST_METHOD" in environment) {
					// GATEWAY_INTERFACE must be set according to the spec for it to be a cgi request
					// REQUEST_METHOD must also be set
					handleCgiRequest!(fun, CustomCgi, maxContentLength)();
				} else {
					version(Posix) {
						// https://fast-cgi.github.io/original/#S2.2
						// FCGI_LISTENSOCK_FILENO equals STDIN_FILENO. The standard descriptors STDOUT_FILENO and STDERR_FILENO are closed when the application begins execution. A reliable method for an application to determine whether it was invoked using CGI or FastCGI is to call getpeername(FCGI_LISTENSOCK_FILENO), which returns -1 with errno set to ENOTCONN for a FastCGI application.
						//
						// not sure if that is sane on Windows but tbh it is prolly not important there anyway since there should be a listenspec...
						sockaddr s;
						uint e;
						if(getpeername(0, &s, &e) == -1 && errno == ENOTCONN) {
							serveFastCgi!(fun, CustomCgi, maxContentLength)(this);
							return;
						}
					}
					help:
					import std.stdio;
					writeln("To start a local-only http server, use `thisprogram --listen http://localhost:PORT_NUMBER`");
					writeln("To start a externally-accessible http server, use `thisprogram --listen http://:PORT_NUMBER`");
					writeln("To start a scgi server, use `thisprogram --listen scgi://localhost:PORT_NUMBER`");
					writeln("To test a request on the command line, use `thisprogram REQUEST /path arg=value`");
					writeln("Or copy this program to your web server's cgi-bin folder to run it that way.");
					writeln("If you need FastCGI, you can listen with fcgi:// but note it requires the C fcgi library available in your dynamic load path.");
					writeln();
					writeln("Learn more at https://opendlang.org/library/arsd.cgi.html#Command-line-interface");
				}
			}
		}
	}

	private bool stopRequested = false;

	version(Windows)
		HANDLE iocp;


	/++
		Set to `true` if you want the serve family of functions to return immediately when possible instead of running their own loops.

		History:
			Added November 8, 2026
	+/
	public bool async = false;

	/++
		Returns an array of all local addresses on which this request server is actually listening.

		Since it doesn't have a local address until you start serving, you will need to set [async] to `true`, call one of the `serve*` functions, then you can immediately check this `listeningAddresses` method.

		Returns: The returned type has two members, `protocol`, which tells what it is listening to, and `address` which is the Phobos class representing the local address. You can cast it to [UnixAddress], [InternetAddress], or [Internet6Address] and check methods there, or just print it and its `toString` will give something reasonably human-readable.

		History:
			Added November 26, 2026
	+/
	ListeningAddress[] listeningAddresses() {
		ListeningAddress[] ret;
		foreach(lcm; lcms)
		foreach(listener; lcm.listeners)
			ret ~= ListeningAddress(lcm.protocol, listener.localAddress);
		return ret;
	}

	/// Returned from [listeningAddresses]
	static struct ListeningAddress {
		string protocol;
		Address address;
	}

	/++
		Runs the embedded HTTP thread server specifically, regardless of which build configuration you have.

		If you want the forking worker process server, you do need to compile with the embedded_httpd_processes config though.
	+/
	void serveEmbeddedHttp(alias fun, CustomCgi = Cgi, long maxContentLength = defaultMaxContentLength)(ThisFor!fun _this) {
		initBeforeListen();

		stopRequested = false;
		static if(__traits(isStaticFunction, fun))
			alias funToUse = fun;
		else
			void funToUse(CustomCgi cgi) {
				static if(__VERSION__ > 2097)
					__traits(child, _this, fun)(cgi);
				else static assert(0, "Not implemented in your compiler version!");
			}
		auto manager = this.listenSpec is null ?
			new ListeningConnectionManager(&this, listeningHost, listeningPort, &doThreadHttpConnection!(CustomCgi, funToUse)) :
			new ListeningConnectionManager(&this, this.listenSpec, &doThreadHttpConnection!(CustomCgi, funToUse));
		dropPrivileges();
		manager.protocol = "http";
		manager.startAccepting();
		if(!async)
			manager.runLoop();
	}

	/++
		Runs the embedded SCGI server specifically, regardless of which build configuration you have.
	+/
	void serveScgi(alias fun, CustomCgi = Cgi, long maxContentLength = defaultMaxContentLength)() {
		initBeforeListen();
		stopRequested = false;
		auto manager = this.listenSpec is null ?
			new ListeningConnectionManager(&this, listeningHost, listeningPort, &doThreadScgiConnection!(CustomCgi, fun, maxContentLength)) :
			new ListeningConnectionManager(&this, this.listenSpec, &doThreadScgiConnection!(CustomCgi, fun, maxContentLength));
		dropPrivileges();
		manager.protocol = "scgi";
		manager.startAccepting();
		if(!async)
			manager.runLoop();
	}

	/++
		Serves a single "connection", but the connection is spoken on stdin and stdout instead of on a socket.

		Intended for cases like working from systemd, like discussed here: [https://forum.dlang.org/post/avmkfdiitirnrenzljwc@forum.dlang.org]

		History:
			Added May 29, 2021
	+/
	void serveSingleHttpConnectionOnStdio(alias fun, CustomCgi = Cgi, long maxContentLength = defaultMaxContentLength)() {
		doThreadHttpConnectionGuts!(CustomCgi, fun, true)(new FakeSocketForStdin());
	}

	/++
		The [stop] function sets a flag that request handlers can (and should) check periodically. If a handler doesn't
		respond to this flag, the library will force the issue. This determines when and how the issue will be forced.
	+/
	enum ForceStop {
		/++
			Stops accepting new requests, but lets ones already in the queue start and complete before exiting.
		+/
		afterQueuedRequestsComplete,
		/++
			Finishes requests already started their handlers, but drops any others in the queue. Streaming handlers
			should cooperate and exit gracefully, but if they don't, it will continue waiting for them.
		+/
		afterCurrentRequestsComplete,
		/++
			Partial response writes will throw an exception, cancelling any streaming response, but complete
			writes will continue to process. Request handlers that respect the stop token will also gracefully cancel.
		+/
		cancelStreamingRequestsEarly,
		/++
			All writes will throw.
		+/
		cancelAllRequestsEarly,
		/++
			Use OS facilities to forcibly kill running threads. The server process will be in an undefined state after this call (if this call ever returns).
		+/
		forciblyTerminate,
	}

	version(embedded_httpd_processes) {} else
	/++
		Stops serving after the current requests are completed.

		Bugs:
			Not implemented on version=embedded_httpd_processes or version=fastcgi.

			The stopPriority is not yet fully implemented.

		History:
			Deprecated on September 22, 2026 due to being `static`. Instead, try [implicitRequestServer].requestStop or keep your own instance and call [requestStop] on it.
	+/
	deprecated("Use `instance.requestStop` instead. If you didn't make your own instance, try `implicitRequestServer.requestStop()`.")
	static void stop(ForceStop stopPriority = ForceStop.afterCurrentRequestsComplete) {
		if(implicitRequestServer)
			implicitRequestServer.requestStop(stopPriority);
	}

	/++
		History:
			Added September 22, 2026 (dub v13.0)
	+/
	void requestStop(ForceStop stopPriority = ForceStop.afterCurrentRequestsComplete) shared {
		stopRequested = true;

		auto us = cast(RequestServer*) &this; // just casting away shared though tbh this is improper and it should be protected by a mutex...
		if(us.el)
		foreach(lcm; us.lcms)
			us.el.removeAnchor(lcm);

		us.lcms = null;
	}

	ListeningConnectionManager[] lcms;
	arsd.core.ICoreEventLoop el;
}

class AuthorizationRequiredException : Exception {
	string type;
	string realm;
	this(string type, string realm, string file, size_t line) {
		this.type = type;
		this.realm = realm;

		super("Authorization Required", file, line);
	}
}

private alias AliasSeq(T...) = T;

template ThisFor(alias t) {
	static if(__traits(isStaticFunction, t)) {
		alias ThisFor = AliasSeq!();
	} else {
		alias ThisFor = __traits(parent, t);
	}
}

version(embedded_httpd_processes)
void serveEmbeddedHttpdProcesses(alias fun, CustomCgi = Cgi)(RequestServer* params) {
	import core.sys.posix.unistd;
	import core.sys.posix.sys.socket;
	import core.sys.posix.netinet.in_;
	//import std.c.linux.socket;

	int sock = socket(AF_INET, SOCK_STREAM, 0);
	if(sock == -1)
		throw new Exception("socket");

	cloexec(sock);

	{

		sockaddr_in addr;
		addr.sin_family = AF_INET;
		addr.sin_port = htons(params.listeningPort);
		auto lh = params.listeningHost;
		if(lh.length) {
			if(inet_pton(AF_INET, lh.toStringz(), &addr.sin_addr.s_addr) != 1)
				throw new Exception("bad listening host given, please use an IP address.\nExample: --listening-host 127.0.0.1 means listen only on Localhost.\nExample: --listening-host 0.0.0.0 means listen on all interfaces.\nOr you can pass any other single numeric IPv4 address.");
		} else
			addr.sin_addr.s_addr = INADDR_ANY;

		// HACKISH
		int on = 1;
		setsockopt(sock, SOL_SOCKET, SO_REUSEADDR, &on, on.sizeof);
		// end hack


		if(bind(sock, cast(sockaddr*) &addr, addr.sizeof) == -1) {
			close(sock);
			throw new Exception("bind");
		}

		// FIXME: if this queue is full, it will just ignore it
		// and wait for the client to retransmit it. This is an
		// obnoxious timeout condition there.
		if(sock.listen(128) == -1) {
			close(sock);
			throw new Exception("listen");
		}
		params.dropPrivileges();
	}

	int processCount;
	pid_t newPid;
	reopen:
	while(processCount < processPoolSize) {
		newPid = fork();
		if(newPid == 0) {
			// start serving on the socket
			//ubyte[4096] backingBuffer;
			for(;;) {
				bool closeConnection;
				uint i;
				sockaddr addr;
				i = addr.sizeof;

				int s = accept(sock, &addr, &i);
				int opt = 1;
				import core.sys.posix.netinet.tcp;
				// the Cgi class does internal buffering, so disabling this
				// helps with latency in many cases...
				setsockopt(s, IPPROTO_TCP, TCP_NODELAY, &opt, opt.sizeof);
				cloexec(s);

				try {

					if(s == -1)
						throw new Exception("accept");

					scope(failure) close(s);
					//ubyte[__traits(classInstanceSize, BufferedInputRange)] bufferedRangeContainer;
					auto ir = new BufferedInputRange(params, s);
					//auto ir = emplace!BufferedInputRange(bufferedRangeContainer, s, backingBuffer);

					while(!ir.empty) {
						//ubyte[__traits(classInstanceSize, CustomCgi)] cgiContainer;

						Cgi cgi;
						try {
							cgi = new CustomCgi(ir, &closeConnection);
							cgi._outputFileHandle = cast(CgiConnectionHandle) s;
							// if we have a single process and the browser tries to leave the connection open while concurrently requesting another, it will block everything an deadlock since there's no other server to accept it. By closing after each request in this situation, it tells the browser to serialize for us.
							if(processPoolSize <= 1)
								closeConnection = true;
							//cgi = emplace!CustomCgi(cgiContainer, ir, &closeConnection);
						} catch(ConnectionException ce) {
							closeConnection = true;
						} catch(HttpVersionNotSupportedException he) {
							sendAll(ir.source, plainHttpError(false, "505 HTTP Version Not Supported", he));
							closeConnection = true;
							break;
						} catch(Throwable t) {
							// a construction error is either bad code or bad request; bad request is what it should be since this is bug free :P
							// anyway let's kill the connection
							version(CRuntime_Musl) {
								// LockingTextWriter fails here
								// so working around it
								auto estr = t.toString();
								stderr.rawWrite(estr);
								stderr.rawWrite("\n");
							} else
								stderr.writeln(t.toString());
							sendAll(ir.source, plainHttpError(false, "400 Bad Request", t));
							closeConnection = true;
							break;
						}
						assert(cgi !is null);
						scope(exit)
							cgi.dispose();

						try {
							fun(cgi);
							cgi.close();
							if(cgi.websocketMode)
								closeConnection = true;

						} catch(AuthorizationRequiredException are) {
							cgi.setResponseStatus("401 Authorization Required");
							cgi.header ("WWW-Authenticate: "~are.type~" realm=\""~are.realm~"\"");
							cgi.close();
						} catch(ConnectionException ce) {
							closeConnection = true;
						} catch(Throwable t) {
							// a processing error can be recovered from
							version(CRuntime_Musl) {
								// LockingTextWriter fails here
								// so working around it
								auto estr = t.toString();
								stderr.rawWrite(estr);
							} else {
								stderr.writeln(t.toString);
							}
							if(!handleException(cgi, t))
								closeConnection = true;
						}

						if(closeConnection) {
							ir.source.close();
							break;
						} else {
							if(!ir.empty)
								ir.popFront(); // get the next
							else if(ir.sourceClosed) {
								ir.source.close();
							}
						}
					}

					ir.source.close();
				} catch(Throwable t) {
					version(CRuntime_Musl) {} else
						debug writeln(t);
					// most likely cause is a timeout
				}
			}
		} else if(newPid < 0) {
			throw new Exception("fork failed");
		} else {
			processCount++;
		}
	}

	// the parent should wait for its children...
	if(newPid) {
		import core.sys.posix.sys.wait;

		try_wait:

		int status;
		while(-1 != wait(&status)) {
			version(CRuntime_Musl) {} else {
				import std.stdio; writeln("Process died ", status);
			}
			processCount--;
			goto reopen;
		}
		close(sock);
	}
}

void serveFastCgi(alias fun, CustomCgi = Cgi, long maxContentLength = defaultMaxContentLength)(RequestServer params) {
	//         SetHandler fcgid-script
	FCGX_Stream* input, output, error;
	FCGX_ParamArray env;

	if(!loadFastCgiLibrary()) {
		throw new Exception("unable to load fastcgi C library");
	}

	const(ubyte)[] getFcgiChunk() {
		const(ubyte)[] ret;
		while(fastcgi.FCGX_HasSeenEOF(input) != -1)
			ret ~= cast(ubyte) fastcgi.FCGX_GetChar(input);
		return ret;
	}

	void writeFcgi(const(ubyte)[] data) {
		fastcgi.FCGX_PutStr(data.ptr, cast(int) data.length, output);
	}

	void doARequest() {
		string[string] fcgienv;

		for(auto e = env; e !is null && *e !is null; e++) {
			string cur = to!string(*e);
			auto idx = cur.indexOf("=");
			string name, value;
			if(idx == -1)
				name = cur;
			else {
				name = cur[0 .. idx];
				value = cur[idx + 1 .. $];
			}

			fcgienv[name] = value;
		}

		void flushFcgi() {
			fastcgi.FCGX_FFlush(output);
		}

		Cgi cgi;
		try {
			cgi = new CustomCgi(maxContentLength, fcgienv, &getFcgiChunk, &writeFcgi, &flushFcgi);
		} catch(Throwable t) {
			fastcgi.FCGX_PutStr(cast(ubyte*) t.msg.ptr, cast(int) t.msg.length, error);
			writeFcgi(cast(const(ubyte)[]) plainHttpError(true, "400 Bad Request", t));
			return; //continue;
		}
		assert(cgi !is null);
		scope(exit) cgi.dispose();
		try {
			fun(cgi);
			cgi.close();
		} catch(AuthorizationRequiredException are) {
			cgi.setResponseStatus("401 Authorization Required");
			cgi.header ("WWW-Authenticate: "~are.type~" realm=\""~are.realm~"\"");
			cgi.close();
		} catch(Throwable t) {
			// log it to the error stream
			fastcgi.FCGX_PutStr(cast(ubyte*) t.msg.ptr, cast(int) t.msg.length, error);
			// handle it for the user, if we can
			if(!handleException(cgi, t))
				return; // continue;
		}
	}

	ushort lp;
	string host;
	if(params.listenSpec is null) {
		lp = params.listeningPort;
		host = params.listeningHost;
	} else {
		auto pls = ListeningConnectionManager.parseListenSpec(params.listenSpec);
		if(pls.port.length != 1)
			throw new Exception("more than one listenspec not supported for fastcgi");
		lp = pls.port[0];
		host = pls.host[0];
	}

	FCGX_Request request;
	if(lp || !host.empty) {
		// if a listening port was specified on the command line, we want to spawn ourself
		// (needed for nginx without spawn-fcgi, e.g. on Windows)
		fastcgi.FCGX_Init();

		int sock;

		if(host.startsWith("unix:")) {
			sock = fastcgi.FCGX_OpenSocket(toStringz(params.listeningHost["unix:".length .. $]), 12);
		} else if(host.startsWith("abstract:")) {
			sock = fastcgi.FCGX_OpenSocket(toStringz("\0" ~ params.listeningHost["abstract:".length .. $]), 12);
		} else {
			sock = fastcgi.FCGX_OpenSocket(toStringz(params.listeningHost ~ ":" ~ to!string(lp)), 12);
		}

		if(sock < 0)
			throw new Exception("Couldn't listen on the port");
		fastcgi.FCGX_InitRequest(&request, sock, 0);
		while(fastcgi.FCGX_Accept_r(&request) >= 0) {
			input = request.inStream;
			output = request.outStream;
			error = request.errStream;
			env = request.envp;
			doARequest();
		}
	} else {
		// otherwise, assume the httpd is doing it (the case for Apache, IIS, and Lighttpd)
		// using the version with a global variable since we are separate processes anyway
		while(fastcgi.FCGX_Accept(&input, &output, &error, &env) >= 0) {
			doARequest();
		}
	}
}

/// Returns the default listening port for the current cgi configuration. 8085 for embedded httpd, 4000 for scgi, irrelevant for others.
ushort defaultListeningPort() @safe {
	version(embedded_httpd_processes)
		return 8085;
	else version(embedded_httpd_threads)
		return 8085;
	else version(scgi)
		return 4000;
	else
		return 0;
}

/// Default host for listening. 127.0.0.1 for scgi, null (aka all interfaces) for all others. If you want the server directly accessible from other computers on the network, normally use null. If not, 127.0.0.1 is a bit better. Settable with default handlers with --listening-host command line argument.
string defaultListeningHost() @safe {
	version(embedded_httpd_processes)
		return null;
	else version(embedded_httpd_threads)
		return null;
	else version(scgi)
		return "127.0.0.1";
	else
		return null;

}

/++
	This is the function [GenericMain] calls. View its source for some simple boilerplate you can copy/paste and modify, or you can call it yourself from your `main`.

	Please note that this may spawn other helper processes that will call `main` again. It does this currently for the timer server and event source server (and the quasi-deprecated web socket server).

	Params:
		fun = Your request handler
		CustomCgi = a subclass of Cgi, if you wise to customize it further
		maxContentLength = max POST size you want to allow
		args = command-line arguments

	History:
		Documented Sept 26, 2020.
+/
void cgiMainImpl(alias fun, CustomCgi = Cgi, long maxContentLength = defaultMaxContentLength)(string[] args) if(is(CustomCgi : Cgi)) {
	if(tryAddonServers(args))
		return;

	if(trySimulatedRequest!(fun, CustomCgi)(args))
		return;

	RequestServer server;
	implicitRequestServer = cast(shared(RequestServer*)) &server;
	scope(exit)
		implicitRequestServer = null;
	// you can change the port here if you like
	// server.listeningPort = 9000;

	// then call this to let the command line args override your default
	server.configureFromCommandLine(args);

	// and serve the request(s).
	server.serve!(fun, CustomCgi, maxContentLength)();
}

/++
	When using [cgiMainImpl] (and helpers that use it, such as [GenericMain] and [DispatcherMain]), this shared pointer is set to the implicitly-created [RequestServer] object while `cgiMainImpl` is running.

	History:
		Added September 22, 2026
+/
shared(RequestServer*) implicitRequestServer;

//version(plain_cgi)
void handleCgiRequest(alias fun, CustomCgi = Cgi, long maxContentLength = defaultMaxContentLength)() {
	// standard CGI is the default version


	// Set stdin to binary mode if necessary to avoid mangled newlines
	// the fact that stdin is global means this could be trouble but standard cgi request
	// handling is one per process anyway so it shouldn't actually be threaded here or anything.
	version(Windows) {
		version(Win64)
		_setmode(std.stdio.stdin.fileno(), 0x8000);
		else
		setmode(std.stdio.stdin.fileno(), 0x8000);
	}

	Cgi cgi;
	try {
		cgi = new CustomCgi(maxContentLength);
		version(Posix)
			cgi._outputFileHandle = cast(CgiConnectionHandle) 1; // stdout
		else version(Windows)
			cgi._outputFileHandle = cast(CgiConnectionHandle) GetStdHandle(STD_OUTPUT_HANDLE);
		else static assert(0);
	} catch(Throwable t) {
		version(CRuntime_Musl) {
			// LockingTextWriter fails here
			// so working around it
			auto s = t.toString();
			stderr.rawWrite(s);
			stdout.rawWrite(plainHttpError(true, "400 Bad Request", t));
		} else {
			stderr.writeln(t.msg);
			// the real http server will probably handle this;
			// most likely, this is a bug in Cgi. But, oh well.
			stdout.write(plainHttpError(true, "400 Bad Request", t));
		}
		return;
	}
	assert(cgi !is null);
	scope(exit) cgi.dispose();

	try {
		fun(cgi);
		cgi.close();
	} catch(AuthorizationRequiredException are) {
		cgi.setResponseStatus("401 Authorization Required");
		cgi.header ("WWW-Authenticate: "~are.type~" realm=\""~are.realm~"\"");
		cgi.close();
	} catch (Throwable t) {
		version(CRuntime_Musl) {
			// LockingTextWriter fails here
			// so working around it
			auto s = t.msg;
			stderr.rawWrite(s);
		} else {
			stderr.writeln(t.msg);
		}
		if(!handleException(cgi, t))
			return;
	}
}

/+
	The event loop for embedded_httpd_threads will prolly fiber dispatch
	cgi constructors too, so slow posts will not monopolize a worker thread.

	May want to provide the worker task system just need to ensure all the fibers
	has a big enough stack for real work... would also ideally like to reuse them.


	So prolly bir would switch it to nonblocking. If it would block, it epoll
	registers one shot with this existing fiber to take it over.

		new connection comes in. it picks a fiber off the free list,
		or if there is none, it creates a new one. this fiber handles
		this connection the whole time.

		epoll triggers the fiber when something comes in. it is called by
		a random worker thread, it might change at any time. at least during
		the constructor. maybe into the main body it will stay tied to a thread
		just so TLS stuff doesn't randomly change in the middle. but I could
		specify if you yield all bets are off.

		when the request is finished, if there's more data buffered, it just
		keeps going. if there is no more data buffered, it epoll ctls to
		get triggered when more data comes in. all one shot.

		when a connection is closed, the fiber returns and is then reset
		and added to the free list. if the free list is full, the fiber is
		just freed, this means it will balloon to a certain size but not generally
		grow beyond that unless the activity keeps going.

		256 KB stack i thnk per fiber. 4,000 active fibers per gigabyte of memory.

	So the fiber has its own magic methods to read and write. if they would block, it registers
	for epoll and yields. when it returns, it read/writes and then returns back normal control.

	basically you issue the command and it tells you when it is done

	it needs to DEL the epoll thing when it is closed. add it when opened. mod it when anther thing issued

+/

/++
	The stack size when a fiber is created. You can set this from your main or from a shared static constructor
	to optimize your memory use if you know you don't need this much space. Be careful though, some functions use
	more stack space than you realize and a recursive function (including ones like in dom.d) can easily grow fast!

	History:
		Added July 10, 2021. Previously, it used the druntime default of 16 KB.
+/
__gshared size_t fiberStackSize = 4096 * 100;


class FiberCapableCgiSocket : Socket {
	version(Windows) {
		SOCKET handle;

		DWORD lastAnswer;
		ubyte[1024] scratchBuffer;
		static assert(scratchBuffer.length > sockaddr_in.sizeof * 2 + 32);

		WSABUF[1] buffer;
		OVERLAPPED overlapped;

		override void blocking(bool) {} // meaningless to us, just ignore it.

		void associateIocp(arsd.core.CallbackHelper cb) {
			if(requestServer.iocp)
				arsd.core.Win32Enforce!CreateIoCompletionPort(cast(HANDLE) handle, requestServer.iocp, cast(ULONG_PTR) cast(void*) cb, 0);
		}

		__gshared static typeof(&GetAcceptExSockaddrs) lpfnGetAcceptExSockaddrs;

		bool addressesParsed;
		Address la;
		Address ra;

		private void populateAddresses() {
			if(addressesParsed)
				return;
			addressesParsed = true;

			int lalen, ralen;

			sockaddr_in* la;
			sockaddr_in* ra;

			lpfnGetAcceptExSockaddrs(
				scratchBuffer.ptr,
				0, // same as in the AcceptEx call!
				sockaddr_in.sizeof + 16,
				sockaddr_in.sizeof + 16,
				cast(sockaddr**) &la,
				&lalen,
				cast(sockaddr**) &ra,
				&ralen
			);

			if(la)
				this.la = new InternetAddress(*la);
			if(ra)
				this.ra = new InternetAddress(*ra);

		}

		override @property @trusted Address localAddress() {
			populateAddresses();
			return la;
		}
		override @property @trusted Address remoteAddress() {
			populateAddresses();
			return ra;
		}
	}

	CgiFiber fiber_;
	CgiFiber fiber() { return fiber_; }
	void fiber(CgiFiber f) {
		fiber_ = f;
		version(Windows) {
			associateIocp(f.callbackHelper);
		}

	}
	RequestServer* requestServer;

	this(RequestServer* requestServer, AddressFamily af, SocketType socketType) {
		assert(requestServer !is null);
		this.requestServer = requestServer;

		version(Windows) {
			if(requestServer.actuallyUseFiber) {
				auto handle = WSASocketW(af, socketType, 0, null, 0, 1 /*WSA_FLAG_OVERLAPPED*/);
				if(!handle)
					throw new Exception("WSASocketW");
				this.handle = handle;

				super(cast(socket_t) handle, af);
			} else {
				super(af, socketType);
			}
		} else {
			super(af, socketType);
		}
	}

	version(Windows)
	this(SOCKET handle, AddressFamily af) {
		super(cast(socket_t) handle, af);
	}

	this() pure @safe nothrow {}

	// cgi.d only receives connections, it never makes them, so this is ok
	override void connect(Address to) { assert(0); }

	// I might go back and implement these for udp things.
	override ptrdiff_t receiveFrom(scope void[] buf, SocketFlags flags, ref Address from) @trusted {
		assert(0);
	}
	override ptrdiff_t receiveFrom(scope void[] buf, SocketFlags flags) @trusted {
		assert(0);
	}
	override ptrdiff_t sendTo(scope const(void)[] buf, SocketFlags flags, Address to) @trusted {
		assert(0);
	}
	override ptrdiff_t sendTo(scope const(void)[] buf, SocketFlags flags) @trusted {
		assert(0);
	}

}

class ListeningSocket : FiberCapableCgiSocket {
	bool actuallyUseFiber;
	arsd.core.CallbackHelper callbackHelper;
	ListeningConnectionManager lcm;
	AddressFamily af;
	SocketType socketType;

	this(ListeningConnectionManager lcm, RequestServer* requestServer, AddressFamily af, SocketType type) {
		this.af = af;
		this.socketType = type;
		this.lcm = lcm;
		if(requestServer && requestServer.actuallyUseFiber) {
			actuallyUseFiber = true;

		}
		super(requestServer, af, type);
		version(Windows) {
			this.callbackHelper = new arsd.core.CallbackHelper(&acceptComplete);
			associateIocp(this.callbackHelper);
		}
	}

	version(Windows)
	void acceptComplete() {
		// we have a new connection, issue the first receive on it and issue the next accept
		assert(lcm);

		auto sn = this.accepted;

		this.accept(); // kick off another get

		cloexec(sn);
		if(lcm.tcp) {
			// disable Nagle's algorithm to avoid a 40ms delay when we send/recv
			// on the socket because we do some buffering internally. I think this helps,
			// certainly does for small requests, and I think it does for larger ones too
			sn.setOption(SocketOptionLevel.TCP, SocketOption.TCP_NODELAY, 1);

			sn.setOption(SocketOptionLevel.SOCKET, SocketOption.RCVTIMEO, dur!"seconds"(10));
		}

		lcm.handler(sn, requestServer);
	}

	override CgiSocket accept() @trusted {
		version(Windows)
		if(actuallyUseFiber) {
			__gshared static LPFN_ACCEPTEX lpfnAcceptEx;

			synchronized(typeid(this))
			if(lpfnAcceptEx is null) {
				DWORD dwBytes;
				GUID GuidAcceptEx = WSAID_ACCEPTEX;

				auto iResult = WSAIoctl(handle, 0xc8000006 /*SIO_GET_EXTENSION_FUNCTION_POINTER*/,
						&GuidAcceptEx, GuidAcceptEx.sizeof,
						&lpfnAcceptEx, lpfnAcceptEx.sizeof,
						&dwBytes, null, null);

				GuidAcceptEx = WSAID_GETACCEPTEXSOCKADDRS;
				iResult = WSAIoctl(handle, 0xc8000006 /*SIO_GET_EXTENSION_FUNCTION_POINTER*/,
						&GuidAcceptEx, GuidAcceptEx.sizeof,
						&lpfnGetAcceptExSockaddrs, lpfnGetAcceptExSockaddrs.sizeof,
						&dwBytes, null, null);

			}

			auto nh = WSASocketW(af, socketType, 0, null, 0, 1 /*WSA_FLAG_OVERLAPPED*/);
			auto pfa = new CgiSocket(nh, this.addressFamily);
			pfa.handle = nh;
			pfa.requestServer = requestServer;
			accepted = pfa;

			SOCKET pendingForAccept = pfa.handle;
			DWORD ignored;

			overlapped.hEvent = requestServer.hEvent;

			auto ret = lpfnAcceptEx(
				handle,
				pendingForAccept,
				// buffer to receive up front
				pfa.scratchBuffer.ptr,
				0,
				// size of local and remote addresses. normally + 16.
				sockaddr_in.sizeof + 16,
				sockaddr_in.sizeof + 16,
				&ignored, // bytes would be given through the iocp instead but im not even requesting the thing
				&overlapped
			);
			if(!ret) {
				auto error = GetLastError();
				if(error != 997)
					throw new arsd.core.WindowsApiException("AcceptEx", error);
			}

			return pfa;
		}

		auto cgis = cast(CgiSocket) super.accept();
		cgis.register();
		return cgis;
	}

	protected override Socket accepting() {
		return new CgiSocket();
	}

	version(Windows) {
		CgiSocket accepted;
	}
}

class CgiSocket : FiberCapableCgiSocket {
	this() pure @safe nothrow {}

	version(Windows)
	this(SOCKET handle, AddressFamily af) {
		super(handle, af);
	}

	arsd.core.ICoreEventLoop.UnregisterToken token;

	void register() {
		version(Posix)
		token = arsd.core.getThisThreadEventLoop().registerFd(this.handle);
	}

	void yieldUntilReadable() {
		version(Posix)
		if(auto controller = arsd.core.inSchedulableTask)
			controller.yieldWithUserDefinedWakeup((task) {
				token.subscribeToEvents(true, false, false, task.callbackHelper);
			});
	}

	void yieldUntilWritable() {
		version(Posix)
		if(auto controller = arsd.core.inSchedulableTask)
			controller.yieldWithUserDefinedWakeup((task) {
				token.subscribeToEvents(false, true, false, task.callbackHelper);
			});
	}

	override void close() scope nothrow @nogc @trusted {
		(cast(void delegate() @nogc nothrow scope @trusted) &closeLol)();
	}

	void closeLol() {
		version(Posix)
		if(token) {
			token.unregister();
			token = typeof(token).init;
		}
		super.close();
	}

	protected override Socket accepting() pure nothrow {
		assert(0);
	}

	version(Windows) {
		override ptrdiff_t send(scope const(void)[] buf, SocketFlags flags) @trusted {
			overlapped = overlapped.init;
			overlapped.hEvent = requestServer.hEvent;
			buffer[0].len = cast(DWORD) buf.length;
			buffer[0].buf = cast(ubyte*) buf.ptr;

			void startOperation(arsd.core.SchedulableTask ignored) {
				if(SOCKET_ERROR == WSASend(handle, buffer.ptr, cast(DWORD) buffer.length, null, 0 /* flags */, &overlapped, null)) {
					auto error = GetLastError();
					if(error != 997 && error != 0) {
						throw new arsd.core.WindowsApiException("WSASend", error);
					}
				}
			}

			if(auto controller = arsd.core.inSchedulableTask) {
				if(overlapped.hEvent) {
					startOperation(null);
					controller.yieldUntilSignaled(overlapped.hEvent);
					ResetEvent(overlapped.hEvent);
					GetOverlappedResult(cast(void*) handle, &overlapped, &lastAnswer, false);
				} else {
					// using iocp
					controller.yieldWithUserDefinedWakeup(&startOperation);
					lastAnswer = cast(DWORD) overlapped.hEvent; // set there by arsd.core in a filthy hack
				}
			} else assert(0);

			return lastAnswer;
		}
		override ptrdiff_t receive(scope void[] buf, SocketFlags flags) @trusted {
			overlapped = overlapped.init;
			buffer[0].len = cast(DWORD) buf.length;
			buffer[0].buf = cast(ubyte*) buf.ptr;
			overlapped.hEvent = requestServer.hEvent;

			DWORD flags2 = 0;

			void startOperation(arsd.core.SchedulableTask ignored) {
				if(SOCKET_ERROR == WSARecv(handle, buffer.ptr, cast(DWORD) buffer.length, null, &flags2 /* flags */, &overlapped, null)) {
					auto error = GetLastError();
					if(error != 997 && error != 0) {
						throw new arsd.core.WindowsApiException("WSARecv", error);
					}
				}
			}

			if(auto controller = arsd.core.inSchedulableTask) {
				if(overlapped.hEvent) {
					startOperation(null);
					controller.yieldUntilSignaled(overlapped.hEvent);
					ResetEvent(overlapped.hEvent);
					GetOverlappedResult(cast(void*) handle, &overlapped, &lastAnswer, false);
				} else {
					// using iocp
					controller.yieldWithUserDefinedWakeup(&startOperation);
					lastAnswer = cast(DWORD) overlapped.hEvent; // put there by arsd.core in a filthy hack
				}
			} else assert(0);

			return lastAnswer;
		}

		// lol overload sets
		alias send = typeof(super).send;
		alias receive = typeof(super).receive;
		alias sendTo = typeof(super).sendTo;
		alias receiveFrom = typeof(super).receiveFrom;
	}
}

class CgiFiber : arsd.core.SchedulableTask {
	private RequestServer* rs;
	private void function(CgiSocket, RequestServer*) f_handler;

	CgiSocket connection;
	void delegate(CgiSocket, RequestServer*) handler;

	private void f_handler_dg(CgiSocket s, RequestServer* rs) { // to avoid extra allocation w/ function
		f_handler(s, rs);
	}
	this(RequestServer* rs, void function(CgiSocket, RequestServer*) handler) {
		this.f_handler = handler;
		this(rs, &f_handler_dg);
	}

	this(RequestServer* rs, void delegate(CgiSocket, RequestServer*) handler) {
		this.rs = rs;
		this.handler = handler;
		super(&run, fiberStackSize);
	}

	void run() {
		import arsd.core;
		try {
			handler(connection, rs);
		} catch(Throwable t) {
			logSwallowedException(t);
			if(connection) {
				try
					connection.close();
				catch(Throwable t2) {
					logSwallowedException(t2);
				}
			}
		}
		// let it terminate
	}
}

version(Windows) {

extern(Windows) private {

	import core.sys.windows.mswsock;

	alias GROUP=uint;
	alias LPWSAPROTOCOL_INFOW = void*;
	SOCKET WSASocketW(int af, int type, int protocol, LPWSAPROTOCOL_INFOW lpProtocolInfo, GROUP g, DWORD dwFlags);
	alias WSASend = arsd.core.WSASend;
	alias WSARecv = arsd.core.WSARecv;
	alias WSABUF = arsd.core.WSABUF;

	/+
	int WSASend(SOCKET s, LPWSABUF lpBuffers, DWORD dwBufferCount, LPDWORD lpNumberOfBytesSent, DWORD dwFlags, LPWSAOVERLAPPED lpOverlapped, LPWSAOVERLAPPED_COMPLETION_ROUTINE lpCompletionRoutine);
	int WSARecv(SOCKET s, LPWSABUF lpBuffers, DWORD dwBufferCount, LPDWORD lpNumberOfBytesRecvd, LPDWORD lpFlags, LPWSAOVERLAPPED lpOverlapped, LPWSAOVERLAPPED_COMPLETION_ROUTINE lpCompletionRoutine);

	struct WSABUF {
		ULONG len;
		CHAR  *buf;
	}
	+/
	alias LPWSABUF = WSABUF*;

	alias WSAOVERLAPPED = OVERLAPPED;
	alias LPWSAOVERLAPPED = LPOVERLAPPED;
	/+

	alias LPFN_ACCEPTEX =
		BOOL
		function(
				SOCKET sListenSocket,
				SOCKET sAcceptSocket,
				//_Out_writes_bytes_(dwReceiveDataLength+dwLocalAddressLength+dwRemoteAddressLength) PVOID lpOutputBuffer,
				void* lpOutputBuffer,
				WORD dwReceiveDataLength,
				WORD dwLocalAddressLength,
				WORD dwRemoteAddressLength,
				LPDWORD lpdwBytesReceived,
				LPOVERLAPPED lpOverlapped
			);

	enum WSAID_ACCEPTEX = GUID([0xb5367df1,0xcbac,0x11cf,[0x95,0xca,0x00,0x80,0x5f,0x48,0xa1,0x92]]);
	+/

	enum WSAID_GETACCEPTEXSOCKADDRS = GUID(0xb5367df2,0xcbac,0x11cf,[0x95,0xca,0x00,0x80,0x5f,0x48,0xa1,0x92]);
}

}

void doThreadHttpConnection(CustomCgi, alias fun)(CgiSocket connection, RequestServer* rs) {
	assert(connection !is null);
	if(rs.actuallyUseFiber) {
		auto fiber = new CgiFiber(rs, &doThreadHttpConnectionGuts!(CustomCgi, fun));

		connection.fiber = fiber;

		fiber.connection = connection;
		fiber.runOnThisThread();
	} else {
		doThreadHttpConnectionGuts!(CustomCgi, fun)(connection, rs);
	}
}

/+

/+
	The represents a recyclable per-task arena allocator. The default is to let the GC manage the whole block as a large array, meaning if a reference into it is escaped, it waste memory but is not dangerous. If you don't escape any references to it and don't do anything special, the GC collects it.

	But, if you call `cgi.recyclable = true`, the memory is retained for the next request on the thread. If a reference is escaped, it is the user's problem; it can be modified (and break the `immutable` guarantees!) and thus be memory unsafe. They're taking responsibility for doing it right when they call `escape`. But if they do it right and opt into recycling, the memory is all reused to give a potential boost without requiring the GC's involvement.

	What if one request used an abnormally large amount of memory though? Will recycling it keep that pinned forever? No, that's why it keeps track of some stats. If a working set was significantly above average and not fully utilized for a while, it will just let the GC have it again despite your suggestion to recycle it.

	Be warned that growing the memory block may release the old, smaller block for garbage collection. If you retained references to it, it may not be collectable and lead to some unnecessary memory growth. It is probably best to try to keep the things sized in a continuous block that doesn't have to grow often.

	Internally, it is broken up into a few blocks:
		* the request block. This holds the incoming request and associated data (parsed headers, variables, etc).
		* the scannable block. this holds pointers arrays, classes, etc. associated with this request, so named because the GC scans it.
		* the response block. This holds the output buffer.

	And I may add more later if I decide to open this up to outside user code.

	The scannable block is separate to limit the amount of work the GC has to do; no point asking it to scan that which need not be scanned.

	The request and response blocks are separated because they will have different typical sizes, with the request likely being less predictable. Being able to release one to the GC while recycling the other might help, and having them grow independently (if needed) may also prevent some pain.

	All of this are internal implementation details subject to change at any time without notice. It is valid for my recycle method to do absolutely nothing; the GC also eventually recycles memory!

	Each active task can have its own recyclable memory object. When you recycle it, it is added to a thread-local freelist. If the list is excessively large, entries maybe discarded at random and left for the GC to prevent a temporary burst of activity from leading to a permanent waste of memory.
+/
struct RecyclableMemory {
	private ubyte[] inputBuffer;
	private ubyte[] processedRequestBlock;
	private void[] scannableBlock;
	private ubyte[] outputBuffer;

	RecyclableMemory* next;
}

/++
	This emulates the D associative array interface with a different internal implementation.

	string s = cgi.get["foo"]; // just does cgi.getArray[x][$-1];
	string[] arr = cgi.getArray["foo"];

	"foo" in cgi.get

	foreach(k, v; cgi.get)

	cgi.get.toAA // for compatibility

	// and this can urldecode lazily tbh... in-place even, since %xx is always longer than a single char thing it turns into...
		... but how does it mark that it has already been processed in-place? it'd have to just add it to the index then.

	deprecated alias toAA this;
+/
struct VariableCollection {
	private VariableArrayCollection* vac;

	const(char[]) opIndex(scope const char[] key) {
		return (*vac)[key][$-1];
	}

	const(char[]*) opBinaryRight(string op : "in")(scope const char[] key) {
		return key in (*vac);
	}

	int opApply(int delegate(scope const(char)[] key, scope const(char)[] value) dg) {
		foreach(k, v; *vac) {
			if(auto res = dg(k, v[$-1]))
				return res;
		}
		return 0;
	}

	immutable(string[string]) toAA() {
		string[string] aa;
		foreach(k, v; *vac)
			aa[k.idup] = v[$-1].idup;
		return aa;
	}

	deprecated alias toAA this;
}

struct VariableArrayCollection {
	/+
		This needs the actual implementation of looking it up. As it pulls data, it should
		decode and index for later.

		The index will go into a block attached to the cgi object and it should prolly be sorted
		something like

		[count of names]
		[slice to name][count of values][slice to value, decoded in-place, ...]
		...
	+/
	private Cgi cgi;

	const(char[][]) opIndex(scope const char[] key) {
		return null;
	}

	const(char[][]*) opBinaryRight(string op : "in")(scope const char[] key) {
		return null;
	}

	// int opApply(int delegate(scope const(char)[] key, scope const(char)[][] value) dg)

	immutable(string[string]) toAA() {
		return null;
	}

	deprecated alias toAA this;

}

struct HeaderCollection {

}
+/

void doThreadHttpConnectionGuts(CustomCgi, alias fun, bool alwaysCloseConnection = false)(CgiSocket connection, RequestServer* requestServer) {
	scope(failure) {
		// catch all for other errors
		try {
			sendAll(connection, plainHttpError(false, "500 Internal Server Error", null));
			connection.close();
		} catch(Exception e) {} // swallow it, we're aborting anyway.
	}

	bool closeConnection = alwaysCloseConnection;

	/+
	ubyte[4096] inputBuffer = void;
	ubyte[__traits(classInstanceSize, BufferedInputRange)] birBuffer = void;
	ubyte[__traits(classInstanceSize, CustomCgi)] cgiBuffer = void;

	birBuffer[] = cast(ubyte[]) typeid(BufferedInputRange).initializer()[];
	BufferedInputRange ir = cast(BufferedInputRange) cast(void*) birBuffer.ptr;
	ir.__ctor(connection, inputBuffer[], true);
	+/

	auto ir = new BufferedInputRange(requestServer, connection);

	while(!ir.empty) {
		if(ir.view.length == 0) {
			ir.popFront();
			if(ir.sourceClosed) {
				connection.close();
				closeConnection = true;
				break;
			}
		}

		Cgi cgi;
		try {
			cgi = new CustomCgi(ir, &closeConnection);
			// There's a bunch of these casts around because the type matches up with
			// the -version=.... specifiers, just you can also create a RequestServer
			// and instantiate the things where the types don't match up. It isn't exactly
			// correct but I also don't care rn. Might FIXME and either remove it later or something.
			cgi._outputFileHandle = cast(CgiConnectionHandle) connection.handle;
		} catch(ConnectionClosedException ce) {
			closeConnection = true;
			break;
		} catch(ConnectionException ce) {
			// broken pipe or something, just abort the connection
			closeConnection = true;
			break;
		} catch(HttpVersionNotSupportedException ve) {
			sendAll(connection, plainHttpError(false, "505 HTTP Version Not Supported", ve));
			closeConnection = true;
			break;
		} catch(Throwable t) {
			// a construction error is either bad code or bad request; bad request is what it should be since this is bug free :P
			// anyway let's kill the connection
			version(CRuntime_Musl) {
				stderr.rawWrite(t.toString());
				stderr.rawWrite("\n");
			} else {
				stderr.writeln(t.toString());
			}
			sendAll(connection, plainHttpError(false, "400 Bad Request", t));
			closeConnection = true;
			break;
		}
		assert(cgi !is null);
		scope(exit)
			cgi.dispose();

		try {
			fun(cgi);
			cgi.close();
			if(cgi.websocketMode)
				closeConnection = true;
		} catch(AuthorizationRequiredException are) {
			cgi.setResponseStatus("401 Authorization Required");
			cgi.header ("WWW-Authenticate: "~are.type~" realm=\""~are.realm~"\"");
			cgi.close();
		} catch(ConnectionException ce) {
			// broken pipe or something, just abort the connection
			closeConnection = true;
		} catch(ConnectionClosedException ce) {
			// broken pipe or something, just abort the connection
			closeConnection = true;
		} catch(Throwable t) {
			// a processing error can be recovered from
			version(CRuntime_Musl) {} else
			stderr.writeln(t.toString);
			if(!handleException(cgi, t))
				closeConnection = true;
		}

		if(requestServer && requestServer.stopRequested)
			closeConnection = true;

		if(closeConnection || alwaysCloseConnection) {
			connection.shutdown(SocketShutdown.BOTH);
			connection.close();
			ir.dispose();
			closeConnection = false; // don't reclose after loop
			break;
		} else {
			if(ir.front.length) {
				ir.popFront(); // we can't just discard the buffer, so get the next bit and keep chugging along
			} else if(ir.sourceClosed) {
				ir.source.shutdown(SocketShutdown.BOTH);
				ir.source.close();
				ir.dispose();
				closeConnection = false;
			} else {
				continue;
				// break; // this was for a keepalive experiment
			}
		}
	}

	if(closeConnection) {
		connection.shutdown(SocketShutdown.BOTH);
		connection.close();
		ir.dispose();
	}

	// I am otherwise NOT closing it here because the parent thread might still be able to make use of the keep-alive connection!
}

void doThreadScgiConnection(CustomCgi, alias fun, long maxContentLength)(CgiSocket connection, RequestServer* requestServer) {
	// and now we can buffer
	scope(failure)
		connection.close();

	import al = std.algorithm;

	size_t size;

	string[string] headers;

	auto range = new BufferedInputRange(requestServer, connection);
	more_data:
	auto chunk = range.front();
	// waiting for colon for header length
	auto idx = indexOf(cast(string) chunk, ':');
	if(idx == -1) {
		try {
			range.popFront();
		} catch(Exception e) {
			// it is just closed, no big deal
			connection.close();
			return;
		}
		goto more_data;
	}

	size = to!size_t(cast(string) chunk[0 .. idx]);
	chunk = range.consume(idx + 1);
	// reading headers
	if(chunk.length < size)
		range.popFront(0, size + 1);
	// we are now guaranteed to have enough
	chunk = range.front();
	assert(chunk.length > size);

	idx = 0;
	string key;
	string value;
	foreach(part; al.splitter(chunk, '\0')) {
		if(idx & 1) { // odd is value
			value = cast(string)(part.idup);
			headers[key] = value; // commit
		} else
			key = cast(string)(part.idup);
		idx++;
	}

	enforce(chunk[size] == ','); // the terminator

	range.consume(size + 1);
	// reading data
	// this will be done by Cgi

	const(ubyte)[] getScgiChunk() {
		// we are already primed
		auto data = range.front();
		if(data.length == 0 && !range.sourceClosed) {
			range.popFront(0);
			data = range.front();
		} else if (range.sourceClosed)
			range.source.close();

		range.consume(data.length);

		return data;
	}

	void writeScgi(const(ubyte)[] data) {
		sendAll(connection, data);
	}

	void flushScgi() {
		// I don't *think* I have to do anything....
	}

	Cgi cgi;
	try {
		cgi = new CustomCgi(maxContentLength, headers, &getScgiChunk, &writeScgi, &flushScgi);
		cgi._outputFileHandle = cast(CgiConnectionHandle) connection.handle;
	} catch(Throwable t) {
		sendAll(connection, plainHttpError(true, "400 Bad Request", t));
		connection.close();
		return; // this connection is dead
	}
	assert(cgi !is null);
	scope(exit) cgi.dispose();
	try {
		fun(cgi);
		cgi.close();
		connection.close();
	} catch(AuthorizationRequiredException are) {
		cgi.setResponseStatus("401 Authorization Required");
		cgi.header ("WWW-Authenticate: "~are.type~" realm=\""~are.realm~"\"");
		cgi.close();
	} catch(Throwable t) {
		// no std err
		if(!handleException(cgi, t)) {
			connection.close();
			return;
		} else {
			connection.close();
			return;
		}
	}
}

string printDate(DateTime date) {
	char[29] buffer = void;
	printDateToBuffer(date, buffer[]);
	return buffer.idup;
}

int printDateToBuffer(DateTime date, char[] buffer) @nogc {
	assert(buffer.length >= 29);
	// 29 static length ?

	static immutable daysOfWeek = [
		"Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"
	];

	static immutable months = [
		null, "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"
	];

	buffer[0 .. 3] = daysOfWeek[date.dayOfWeek];
	buffer[3 .. 5] = ", ";
	buffer[5] = date.day / 10 + '0';
	buffer[6] = date.day % 10 + '0';
	buffer[7] = ' ';
	buffer[8 .. 11] = months[date.month];
	buffer[11] = ' ';
	auto y = date.year;
	buffer[12] = cast(char) (y / 1000 + '0'); y %= 1000;
	buffer[13] = cast(char) (y / 100 + '0'); y %= 100;
	buffer[14] = cast(char) (y / 10 + '0'); y %= 10;
	buffer[15] = cast(char) (y + '0');
	buffer[16] = ' ';
	buffer[17] = date.hour / 10 + '0';
	buffer[18] = date.hour % 10 + '0';
	buffer[19] = ':';
	buffer[20] = date.minute / 10 + '0';
	buffer[21] = date.minute % 10 + '0';
	buffer[22] = ':';
	buffer[23] = date.second / 10 + '0';
	buffer[24] = date.second % 10 + '0';
	buffer[25 .. $] = " GMT";

	return 29;
}


// Referencing this gigantic typeid seems to remind the compiler
// to actually put the symbol in the object file. I guess the immutable
// assoc array array isn't actually included in druntime
void hackAroundLinkerError() {
      stdout.rawWrite(typeid(const(immutable(char)[][])[immutable(char)[]]).toString());
      stdout.rawWrite(typeid(immutable(char)[][][immutable(char)[]]).toString());
      stdout.rawWrite(typeid(Cgi.UploadedFile[immutable(char)[]]).toString());
      stdout.rawWrite(typeid(Cgi.UploadedFile[][immutable(char)[]]).toString());
      stdout.rawWrite(typeid(immutable(Cgi.UploadedFile)[immutable(char)[]]).toString());
      stdout.rawWrite(typeid(immutable(Cgi.UploadedFile[])[immutable(char)[]]).toString());
      stdout.rawWrite(typeid(immutable(char[])[immutable(char)[]]).toString());
      // this is getting kinda ridiculous btw. Moving assoc arrays
      // to the library is the pain that keeps on coming.

      // eh this broke the build on the work server
      // stdout.rawWrite(typeid(immutable(char)[][immutable(string[])]));
      stdout.rawWrite(typeid(immutable(string[])[immutable(char)[]]).toString());
}





version(all /* fastcgi */) {
	extern(C) {
		struct FCGX_Stream {
			ubyte* rdNext;
			ubyte* wrNext;
			ubyte* stop;
			ubyte* stopUnget;
			int isReader;
			int isClosed;
			int wasFCloseCalled;
			int FCGI_errno;
			void* function(FCGX_Stream* stream) fillBuffProc;
			void* function(FCGX_Stream* stream, int doClose) emptyBuffProc;
			void* data;
		}

		// note: this is meant to be opaque, so don't access it directly
		struct FCGX_Request {
			int requestId;
			int role;
			FCGX_Stream* inStream;
			FCGX_Stream* outStream;
			FCGX_Stream* errStream;
			char** envp;
			void* paramsPtr;
			int ipcFd;
			int isBeginProcessed;
			int keepConnection;
			int appStatus;
			int nWriters;
			int flags;
			int listen_sock;
		}
		alias char** FCGX_ParamArray;
	}

	struct FcgiLib {
		private void* fcgiLibrary;

		extern(C):

		int function(FCGX_Request *request, int sock, int flags) FCGX_InitRequest;
		void function() FCGX_Init;

		int function(FCGX_Request *request) FCGX_Accept_r;

		int function(FCGX_Stream** stdin, FCGX_Stream** stdout, FCGX_Stream** stderr, FCGX_ParamArray* envp) FCGX_Accept;
		int function(FCGX_Stream* stream) FCGX_GetChar;
		int function(const ubyte* str, int n, FCGX_Stream* stream) FCGX_PutStr;
		int function(FCGX_Stream* stream) FCGX_HasSeenEOF;
		int function(FCGX_Stream *stream) FCGX_FFlush;

		int function(const char*, int) FCGX_OpenSocket;
	}

	__gshared FcgiLib* fastcgi;

	bool loadFastCgiLibrary() {
		if(fastcgi !is null)
			return fastcgi.fcgiLibrary !is null;

		fastcgi = new FcgiLib;

		import arsd.core;

		version(Posix) {
			import core.sys.posix.dlfcn;
			fastcgi.fcgiLibrary = dlopen("libfcgi.so", RTLD_LAZY);
			if(fastcgi.fcgiLibrary is null)
				throw ArsdException!"dlopen"("fcgi");
			alias GetProcAddress = dlsym;
			alias FreeLibrary = dlclose;
			alias GetLastError = errno;
			alias SysApiException = ErrnoApiException;
		} else version(Windows) {
			fastcgi.fcgiLibrary = LoadLibraryW("fcgi.dll"w.ptr);
			if(fastcgi.fcgiLibrary is null)
				throw new WindowsApiException("LoadLibraryW fcgi", GetLastError());
			alias SysApiException = WindowsApiException;
		}

		// slicing to exclude fcgiLibrary
		foreach(memberName; __traits(allMembers, FcgiLib)[1 .. $]) {
			auto fn = GetProcAddress(fastcgi.fcgiLibrary, memberName);
			if(fn is null) {
				FreeLibrary(fastcgi.fcgiLibrary);
				fastcgi.fcgiLibrary = null;
				throw new SysApiException("could not load fastcgi fn " ~ memberName, GetLastError);
			}
			__traits(getMember, fastcgi, memberName) = cast(typeof(__traits(getMember, fastcgi, memberName))) fn;
		}

		return true;
	}
}


/* This might go int a separate module eventually. It is a network input helper class. */

import std.socket;

// it is a class primarily for reference semantics
// I might change this interface
/// This is NOT ACTUALLY an input range! It is too different. Historical mistake kinda.
private class BufferedInputRange {
	this(RequestServer* requestServer, CgiSocket source, ubyte[] buffer = null, bool allowGrowth = true) {
		// if they connect but never send stuff to us, we don't want it wasting the process
		// so setting a time out
		if(requestServer && requestServer.actuallyUseFiber) {
			source.blocking = false;
		} else
			{} // this space intentionally left blank

		this.source = source;
		if(buffer is null) {
			underlyingBuffer = new ubyte[4096];
			this.allowGrowth = true;
		} else {
			underlyingBuffer = buffer;
			this.allowGrowth = allowGrowth;
		}

		assert(underlyingBuffer.length);

		// we assume view.ptr is always inside underlyingBuffer
		view = underlyingBuffer[0 .. 0];

		popFront(); // prime
	}

	void dispose() {
	}

	/**
		A slight difference from regular ranges is you can give it the maximum
		number of bytes to consume.

		IMPORTANT NOTE: the default is to consume nothing, so if you don't call
		consume() yourself and use a regular foreach, it will infinitely loop!

		The default is to do what a normal range does, and consume the whole buffer
		and wait for additional input.

		You can also specify 0, to append to the buffer, or any other number
		to remove the front n bytes and wait for more.
	*/
	void popFront(size_t maxBytesToConsume = 0 /*size_t.max*/, size_t minBytesToSettleFor = 0, bool skipConsume = false) {
		if(sourceClosed)
			throw new ConnectionClosedException("can't get any more data from a closed source");
		if(!skipConsume)
			consume(maxBytesToConsume);

		// we might have to grow the buffer
		if(minBytesToSettleFor > underlyingBuffer.length || view.length == underlyingBuffer.length) {
			if(allowGrowth) {
			//import std.stdio; writeln("growth");
				auto viewStart = view.ptr - underlyingBuffer.ptr;
				size_t growth = 4096;
				// make sure we have enough for what we're being asked for
				if(minBytesToSettleFor > 0 && minBytesToSettleFor - underlyingBuffer.length > growth)
					growth = minBytesToSettleFor - underlyingBuffer.length;
				//import std.stdio; writeln(underlyingBuffer.length, " ", viewStart, " ", view.length, " ", growth,  " ", minBytesToSettleFor, " ", minBytesToSettleFor - underlyingBuffer.length);
				underlyingBuffer.length += growth;
				view = underlyingBuffer[viewStart .. view.length];
			} else
				throw new Exception("No room left in the buffer");
		}

		do {
			auto freeSpace = underlyingBuffer[view.ptr - underlyingBuffer.ptr + view.length .. $];
			try_again:
			auto ret = source.receive(freeSpace);
			if(ret == Socket.ERROR) {
				if(wouldHaveBlocked()) {
					source.yieldUntilReadable();
					goto try_again;
				}
				version(Posix) {
					import core.stdc.errno;
					if(errno == EINTR || errno == EAGAIN) {
						goto try_again;
					}
					if(errno == ECONNRESET) {
						sourceClosed = true;
						return;
					}
				}
				throw new Exception(lastSocketError); // FIXME
			}
			if(ret == 0) {
				sourceClosed = true;
				return;
			}

			//import std.stdio; writeln(view.ptr); writeln(underlyingBuffer.ptr); writeln(view.length, " ", ret, " = ", view.length + ret);
			view = underlyingBuffer[view.ptr - underlyingBuffer.ptr .. view.length + ret];
			//import std.stdio; writeln(cast(string) view);
		} while(view.length < minBytesToSettleFor);
	}

	/// Removes n bytes from the front of the buffer, and returns the new buffer slice.
	/// You might want to idup the data you are consuming if you store it, since it may
	/// be overwritten on the new popFront.
	///
	/// You do not need to call this if you always want to wait for more data when you
	/// consume some.
	ubyte[] consume(size_t bytes) {
		//import std.stdio; writeln("consuime ", bytes, "/", view.length);
		view = view[bytes > $ ? $ : bytes .. $];
		if(view.length == 0) {
			view = underlyingBuffer[0 .. 0]; // go ahead and reuse the beginning
			/*
			writeln("HERE");
			popFront(0, 0, true); // try to load more if we can, checks if the source is closed
			writeln(cast(string)front);
			writeln("DONE");
			*/
		}
		return front;
	}

	bool empty() {
		return sourceClosed && view.length == 0;
	}

	ubyte[] front() {
		return view;
	}

	@system invariant() {
		assert(view.ptr >= underlyingBuffer.ptr);
		// it should never be equal, since if that happens view ought to be empty, and thus reusing the buffer
		assert(view.ptr < underlyingBuffer.ptr + underlyingBuffer.length);
	}

	ubyte[] underlyingBuffer;
	bool allowGrowth;
	ubyte[] view;
	CgiSocket source;
	bool sourceClosed;
}

private class FakeSocketForStdin : CgiSocket {
	import std.stdio;

	this() {
		super();
	}

	private bool closed;

	override ptrdiff_t receive(scope void[] buffer, std.socket.SocketFlags) @trusted {
		if(closed)
			throw new Exception("Closed");
		return stdin.rawRead(buffer).length;
	}

	override ptrdiff_t send(const scope void[] buffer, std.socket.SocketFlags) @trusted {
		if(closed)
			throw new Exception("Closed");
		stdout.rawWrite(buffer);
		return buffer.length;
	}

	override void close() @trusted scope {
		(cast(void delegate() @nogc nothrow) &realClose)();
	}

	override void shutdown(SocketShutdown s) {
		// FIXME
	}

	override void setOption(SocketOptionLevel, SocketOption, scope void[]) {}
	override void setOption(SocketOptionLevel, SocketOption, Duration) {}

	override @property @trusted Address remoteAddress() { return null; }
	override @property @trusted Address localAddress() { return null; }

	void realClose() {
		closed = true;
		try {
			stdin.close();
			stdout.close();
		} catch(Exception e) {

		}
	}
}

import core.atomic;

/**
	This is for internal use only. It was previously public but never stabilized and now to become private.
	It is a small adapter for the arsd.core event loop to distribute new connections across its worker thread pool.
*/
class ListeningConnectionManager {
	version(D_OpenD) mixin EnableSynchronization;

	RequestServer* requestServer;
	string protocol;

	deprecated void listen() {
		startAccepting();
		runLoop();
	}

	void runLoop() {
		auto el = arsd.core.getThisThreadEventLoop();

		el.run();

		if(cleanup)
			cleanup();

	}

	void startAccepting() {
		// note that arsd.core will ignore SIGPIPE

		version(Windows) {
			// please note these are overlapped sockets! so the accept just kicks things off
			foreach(listener; listeners)
				listener.accept();
		}

		foreach(listener; listeners) {
			void upstreamDmdWorkaround(ListeningSocket listener) {
				void doAccept() {
					CgiSocket sn;
					try
						sn = listener.accept(); // don't need to do the acceptCancelable here since the epoll checks it better
					catch(SocketAcceptException e) {
						version(Posix) {
							auto c = e.errorCode;
							if(c == EBADF || c == EFAULT || c == EINVAL || c == ENOTSOCK)
								throw e; // the listener is apparently broken, we can't recover from these
							if(c == EMFILE || c == ENFILE || c == ENOBUFS || c == ENOMEM)
								throw e; // these are in theory recoverable, like waiting for other requests to complete so resources are freed, but really it is just EINTR, EAGAIN, EWOULDBLOCK we can definitely recover from
						}
						return;
					}

					cloexec(sn);
					if(this.tcp) {
						// disable Nagle's algorithm to avoid a 40ms delay when we send/recv
						// on the socket because we do some buffering internally. I think this helps,
						// certainly does for small requests, and I think it does for larger ones too
						sn.setOption(SocketOptionLevel.TCP, SocketOption.TCP_NODELAY, 1);

						sn.setOption(SocketOptionLevel.SOCKET, SocketOption.RCVTIMEO, dur!"seconds"(3));
					}

					this.handler(sn, this.requestServer);
				}

				arsd.core.acceptConnectionsAmongstTaskRunners(listener.handle, &doAccept);
			}
			upstreamDmdWorkaround(listener);
		}

		requestServer.lcms ~= this;
		if(requestServer.el)
			requestServer.el.addAnchor(this);
	}

	//version(linux)
		//int epoll_fd;

	bool tcp;
	void delegate() cleanup;

	private void function(CgiSocket, RequestServer*) fhandler;
	private void dg_handler(CgiSocket s, RequestServer* rs) {
		fhandler(s, rs);
	}

	static struct ParsedListenSpec {
		string[] host;
		ushort[] port;

	}
	static ParsedListenSpec parseListenSpec(string[] listenSpec) {
		ParsedListenSpec pls;

		foreach(spec; listenSpec) {
			/+
				The format:

					protocol://
					address_spec

				Protocol is optional. Must be http, https, scgi, or fastcgi.

				address_spec is either:
					ipv4 address : port
					[ipv6 address] : port
					unix:filename
					abstract:name
					port <which is tcp but on any interface>
			+/

			string protocol;
			string address_spec;

			auto protocolIdx = spec.indexOf("://");
			if(protocolIdx != -1) {
				protocol = spec[0 .. protocolIdx];
				address_spec = spec[protocolIdx + "://".length .. $];
			} else {
				address_spec = spec;
			}

			if(address_spec.startsWith("unix:") || address_spec.startsWith("abstract:")) {
				pls.host ~= address_spec;
				pls.port ~= 0;
			} else {
				auto idx = address_spec.lastIndexOf(":");
				if(idx == -1) {
					pls.host ~= null;
				} else {
					auto as = address_spec[0 .. idx];
					if(as.length >= 3 && as[0] == '[' && as[$-1] == ']')
						as = as[1 .. $-1];
					pls.host ~= as;
				}
				pls.port ~= address_spec[idx + 1 .. $].to!ushort;
			}
		}

		return pls;
	}

	this(RequestServer* requestServer, string[] listenSpec, void function(CgiSocket, RequestServer*) handler) {
		fhandler = handler;
		this(requestServer, listenSpec, &dg_handler);
	}
	this(RequestServer* requestServer, string[] listenSpec, void delegate(CgiSocket, RequestServer*) handler) {
		auto pls = parseListenSpec(listenSpec);

		this(requestServer, pls.host, pls.port, handler);
	}

	this(RequestServer* requestServer, string host, ushort port, void function(CgiSocket, RequestServer*) handler) {
		this(requestServer, [host], [port], handler);
	}
	this(RequestServer* requestServer, string host, ushort port, void delegate(CgiSocket, RequestServer*) handler) {
		this(requestServer, [host], [port], handler);
	}

	this(RequestServer* requestServer, string[] host, ushort[] port, void function(CgiSocket, RequestServer*) handler) {
		fhandler = handler;
		this(requestServer, host, port, &dg_handler);
	}

	this(RequestServer* requestServer, string[] host, ushort[] port, void delegate(CgiSocket, RequestServer*) handler) {
		assert(host.length == port.length);

		this.requestServer = requestServer;
		this.handler = handler;

		listeners.reserve(host.length);

		assert(requestServer !is null);

		void delegate() cleanupLocal;
		foreach(i; 0 .. host.length)
			if(host[i] == "localhost") {
				listeners ~= startListening(this, requestServer, "127.0.0.1", port[i], tcp, cleanupLocal, 128);
				allCleanups ~= cleanupLocal;
				listeners ~= startListening(this, requestServer, "::1", port[i], tcp, cleanupLocal, 128);
				allCleanups ~= cleanupLocal;
			} else {
				listeners ~= startListening(this, requestServer, host[i], port[i], tcp, cleanupLocal, 128);
				allCleanups ~= cleanupLocal;
			}

		foreach(listener; listeners)
			listener.blocking = false;

		this.cleanup = &cleanupAll;
	}

	ListeningSocket[] listeners;
	void delegate(CgiSocket, RequestServer*) handler;

	private void delegate()[] allCleanups;
	private void cleanupAll() {
		foreach(c; allCleanups) {
			if(c)
				c();
		}
	}
}

ListeningSocket startListening(ListeningConnectionManager lcm, RequestServer* requestServer, string host, ushort port, ref bool tcp, ref void delegate() cleanup, int backQueue) {
	ListeningSocket listener;
	if(host.startsWith("unix:")) {
		version(Posix) {
			listener = new ListeningSocket(lcm, requestServer, AddressFamily.UNIX, SocketType.STREAM);
			cloexec(listener);
			string filename = host["unix:".length .. $].idup;
			listener.bind(new UnixAddress(filename));
			cleanup = delegate() {
				listener.close();
				import std.file;
				remove(filename);
			};
			tcp = false;
		} else {
			throw new Exception("unix sockets not supported on this system");
		}
	} else if(host.startsWith("abstract:")) {
		version(linux) {
			listener = new ListeningSocket(lcm, requestServer, AddressFamily.UNIX, SocketType.STREAM);
			cloexec(listener);
			string filename = "\0" ~ host["abstract:".length .. $];
			import std.stdio; stderr.writeln("Listening to abstract unix domain socket: ", host["abstract:".length .. $]);
			listener.bind(new UnixAddress(filename));
			tcp = false;
		} else {
			throw new Exception("abstract unix sockets not supported on this system");
		}
	} else {
		auto address = host.length ? parseAddress(host, port) : new InternetAddress(port);
		listener = new ListeningSocket(lcm, requestServer, address.addressFamily, SocketType.STREAM);
		cloexec(listener);
		listener.setOption(SocketOptionLevel.SOCKET, SocketOption.REUSEADDR, true);
		if(address.addressFamily == AddressFamily.INET6)
			listener.setOption(SocketOptionLevel.IPV6, SocketOption.IPV6_V6ONLY, true);
		listener.bind(address);
		cleanup = delegate() {
			listener.close();
		};
		tcp = true;
	}

	listener.listen(backQueue);

	return listener;
}

// helper function to send a lot to a socket. Since this blocks for the buffer (possibly several times), you should probably call it in a separate thread or something.
void sendAll(CgiSocket s, const(void)[] data, string file = __FILE__, size_t line = __LINE__) {
	if(data.length == 0) return;
	ptrdiff_t amount;
	//import std.stdio; writeln("***",cast(string) data,"///");
	do {
		amount = s.send(data);
		if(amount == Socket.ERROR) {
			if(wouldHaveBlocked()) {
				s.yieldUntilWritable();
				continue;
			}
			throw new ConnectionException(s, lastSocketError, file, line);
		} else if(amount == 0) {
			throw new ConnectionException(s, "Connection closed", file, line);
		}
		assert(amount > 0);

		data = data[amount .. $];
	} while(data.length);
}

class ConnectionException : Exception {
	CgiSocket socket;
	this(CgiSocket s, string msg, string file = __FILE__, size_t line = __LINE__) {
		this.socket = s;
		super(msg, file, line);
	}
}

class HttpVersionNotSupportedException : Exception {
	this(string file = __FILE__, size_t line = __LINE__) {
		super("HTTP Version Not Supported", file, line);
	}
}

alias void delegate(CgiSocket, RequestServer*) CMT;

import core.thread;

/* Done with network helper */

/* Helpers for doing temporary files. Used both here and in web.d */

version(Windows) {
	import core.sys.windows.windows;
	extern(Windows) DWORD GetTempPathW(DWORD, LPWSTR);
	alias GetTempPathW GetTempPath;
}

version(Posix) {
	static import linux = core.sys.posix.unistd;
}

string getTempDirectory() {
	string path;
	version(Windows) {
		wchar[1024] buffer;
		auto len = GetTempPath(1024, buffer.ptr);
		if(len == 0)
			throw new Exception("couldn't find a temporary path");

		auto b = buffer[0 .. len];

		path = to!string(b);
	} else
		path = "/tmp/";

	return path;
}


// I like std.date. These functions help keep my old code and data working with phobos changing.

long sysTimeToDTime(in SysTime sysTime) {
    return convert!("hnsecs", "msecs")(sysTime.stdTime - 621355968000000000L);
}

long dateTimeToDTime(in DateTime dt) {
	return sysTimeToDTime(cast(SysTime) dt);
}

long getUtcTime() { // renamed primarily to avoid conflict with std.date itself
	return sysTimeToDTime(Clock.currTime(UTC()));
}

// NOTE: new SimpleTimeZone(minutes); can perhaps work with the getTimezoneOffset() JS trick
SysTime dTimeToSysTime(long dTime, immutable TimeZone tz = null) {
	immutable hnsecs = convert!("msecs", "hnsecs")(dTime) + 621355968000000000L;
	return SysTime(hnsecs, tz);
}



// this is a helper to read HTTP transfer-encoding: chunked responses
immutable(ubyte[]) dechunk(BufferedInputRange ir) {
	immutable(ubyte)[] ret;

	another_chunk:
	// If here, we are at the beginning of a chunk.
	auto a = ir.front();
	int chunkSize;
	int loc = locationOf(a, "\r\n");
	while(loc == -1) {
		ir.popFront();
		a = ir.front();
		loc = locationOf(a, "\r\n");
	}

	string hex;
	hex = "";
	for(int i = 0; i < loc; i++) {
		char c = a[i];
		if(c >= 'A' && c <= 'Z')
			c += 0x20;
		if((c >= '0' && c <= '9') || (c >= 'a' && c <= 'z')) {
			hex ~= c;
		} else {
			break;
		}
	}

	assert(hex.length);

	int power = 1;
	int size = 0;
	foreach(cc1; retro(hex)) {
		dchar cc = cc1;
		if(cc >= 'a' && cc <= 'z')
			cc -= 0x20;
		int val = 0;
		if(cc >= '0' && cc <= '9')
			val = cc - '0';
		else
			val = cc - 'A' + 10;

		size += power * val;
		power *= 16;
	}

	chunkSize = size;
	assert(size >= 0);

	if(loc + 2 > a.length) {
		ir.popFront(0, a.length + loc + 2);
		a = ir.front();
	}

	a = ir.consume(loc + 2);

	if(chunkSize == 0) { // we're done with the response
		// if we got here, will change must be true....
		more_footers:
		loc = locationOf(a, "\r\n");
		if(loc == -1) {
			ir.popFront();
			a = ir.front;
			goto more_footers;
		} else {
			assert(loc == 0);
			ir.consume(loc + 2);
			goto finish;
		}
	} else {
		// if we got here, will change must be true....
		if(a.length < chunkSize + 2) {
			ir.popFront(0, chunkSize + 2);
			a = ir.front();
		}

		ret ~= (a[0..chunkSize]);

		if(!(a.length > chunkSize + 2)) {
			ir.popFront(0, chunkSize + 2);
			a = ir.front();
		}
		assert(a[chunkSize] == 13);
		assert(a[chunkSize+1] == 10);
		a = ir.consume(chunkSize + 2);
		chunkSize = 0;
		goto another_chunk;
	}

	finish:
	return ret;
}

// I want to be able to get data from multiple sources the same way...
interface ByChunkRange {
	bool empty();
	void popFront();
	const(ubyte)[] front();
}

ByChunkRange byChunk(const(ubyte)[] data) {
	return new class ByChunkRange {
		override bool empty() {
			return !data.length;
		}

		override void popFront() {
			if(data.length > 4096)
				data = data[4096 .. $];
			else
				data = null;
		}

		override const(ubyte)[] front() {
			return data[0 .. $ > 4096 ? 4096 : $];
		}
	};
}

ByChunkRange byChunk(BufferedInputRange ir, size_t atMost) {
	const(ubyte)[] f;

	f = ir.front;
	if(f.length > atMost)
		f = f[0 .. atMost];

	return new class ByChunkRange {
		override bool empty() {
			return atMost == 0;
		}

		override const(ubyte)[] front() {
			return f;
		}

		override void popFront() {
			ir.consume(f.length);
			atMost -= f.length;
			auto a = ir.front();

			if(a.length <= atMost) {
				f = a;
				atMost -= a.length;
				a = ir.consume(a.length);
				if(atMost != 0)
					ir.popFront();
				if(f.length == 0) {
					f = ir.front();
				}
			} else {
				// we actually have *more* here than we need....
				f = a[0..atMost];
				atMost = 0;
				ir.consume(atMost);
			}
		}
	};
}

// http://tools.ietf.org/html/rfc6455

public import arsd.core : WebSocketOpcode, WebSocketFrame;

/++
	WEBSOCKET SUPPORT:

	Full example:
	---
		import arsd.cgi;

		void websocketEcho(Cgi cgi) {
			if(cgi.websocketRequested()) {
				if(cgi.origin != "http://arsdnet.net")
					throw new Exception("bad origin");
				auto websocket = cgi.acceptWebsocket();

				websocket.send("hello");
				websocket.send(" world!");

				auto msg = websocket.recv();
				while(msg.opcode != WebSocketOpcode.close) {
					if(msg.opcode == WebSocketOpcode.text) {
						websocket.send(msg.textData);
					} else if(msg.opcode == WebSocketOpcode.binary) {
						websocket.send(msg.data);
					}

					msg = websocket.recv();
				}

				websocket.close();
			} else {
				cgi.write("You are loading the websocket endpoint in a browser instead of a websocket client. Use a websocket client on this url instead.\n", true);
			}
		}

		mixin GenericMain!websocketEcho;
	---
+/

class WebSocket : arsd.core.WebSocketBase {
	Cgi cgi;

	private this(Cgi cgi) {
		this.cgi = cgi;

		CgiSocket socket = cgi.idlol.source;
		socket.setOption(SocketOptionLevel.SOCKET, SocketOption.RCVTIMEO, dur!"minutes"(5));
	}

	// returns true if data available, false if it timed out
	bool recvAvailable(Duration timeout = dur!"msecs"(0)) {
		if(!waitForNextMessageWouldBlock())
			return true;
		if(isDataPending(timeout))
			return true; // this is kinda a lie.

		return false;
	}

	public override bool lowLevelReceive() {
		auto bfr = cgi.idlol;
		top:
		auto got = bfr.front;
		if(got.length) {
			if(receiveBuffer.length < receiveBufferUsedLength + got.length)
				receiveBuffer.length += receiveBufferUsedLength + got.length;

			receiveBuffer[receiveBufferUsedLength .. receiveBufferUsedLength + got.length] = got[];
			receiveBufferUsedLength += got.length;
			bfr.consume(got.length);

			return true;
		}

		if(bfr.sourceClosed) {
			return false;
		}

		bfr.popFront(0);
		if(bfr.sourceClosed) {
			return false;
		}
		goto top;
	}


	override bool isDataPending(Duration timeout = 0.seconds) {
		CgiSocket socket = cgi.idlol.source;

		if(socket is null || socket.handle == INVALID_CGI_CONNECTION_HANDLE)
			throw new Exception("using closed websocket");

		auto check = new SocketSet();
		check.add(socket);

		auto got = Socket.select(check, null, null, timeout);
		if(got > 0)
			return true;
		return false;
	}

	// note: this blocks
	WebSocketFrame recv() {
		return waitForNextMessage();
	}




	protected override void llshutdown() {
		cgi.close();
	}

	protected override void llclose() {}

	protected override void llsend(ubyte[] data) {
		cgi.write(data);
		cgi.flush();
	}

	override void unregisterAsActiveSocket() {}
	override WebSocketFrame waitGotNothing() {
		throw new ConnectionClosedException("Websocket receive timed out");
	}
	override bool connectionClosedInMiddleOfMessage() {
		throw new ConnectionClosedException("Connection closed in middle of message");
	}
}

/++
	Returns true if the request headers are asking for a websocket upgrade.

	If this returns true, and you want to accept it, call [acceptWebsocket].
+/
bool websocketRequested(Cgi cgi) {
	return
		"sec-websocket-key" in cgi.requestHeaders
		&&
		"connection" in cgi.requestHeaders &&
			cgi.requestHeaders["connection"].asLowerCase().canFind("upgrade")
		&&
		"upgrade" in cgi.requestHeaders &&
			cgi.requestHeaders["upgrade"].asLowerCase().equal("websocket")
		;
}

/++
	If [websocketRequested], you can call this to accept it and upgrade the connection. It returns the new [WebSocket] object you use for future communication on this connection; the `cgi` object should no longer be used.
+/
WebSocket acceptWebsocket(Cgi cgi) {
	assert(!cgi.closed);
	assert(!cgi.outputtedResponseData);
	cgi.setResponseStatus("101 Switching Protocols");
	cgi.header("Upgrade: WebSocket");
	cgi.header("Connection: upgrade");

	string key = cgi.requestHeaders["sec-websocket-key"];
	key ~= "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"; // the defined guid from the websocket spec

	import std.digest.sha;
	auto hash = sha1Of(key);
	auto accept = Base64.encode(hash);

	cgi.header(("Sec-WebSocket-Accept: " ~ accept).idup);

	cgi.websocketMode = true;
	cgi.write("");

	cgi.flush();

	auto ws = new WebSocket(cgi);
	ws.readyState_ = WebSocket.OPEN;
	return ws;
}

// FIXME get websocket to work on other modes, not just embedded_httpd


version(Windows)
{
    version(CRuntime_DigitalMars)
    {
        extern(C) int setmode(int, int) nothrow @nogc;
    }
    else version(CRuntime_Microsoft)
    {
        extern(C) int _setmode(int, int) nothrow @nogc;
        alias setmode = _setmode;
    }
    else static assert(0);
}

version(Posix) {
	import core.sys.posix.unistd;
	version(CRuntime_Musl) {} else {
		private extern(C) int posix_spawn(pid_t*, const char*, void*, void*, const char**, const char**);
	}
}


// FIXME: these aren't quite public yet.
//private:

// template for laziness
void startAddonServer()(string arg) {
	import std.process;
	import std.file;

	version(Posix) {
		import core.sys.posix.unistd;
		pid_t pid;
		const(char)*[16] args;
		args[0] = "ARSD_CGI_ADDON_SERVER";
		args[1] = arg.ptr;
		posix_spawn(&pid, std.file.thisExePath.toStringz,
			null,
			null,
			args.ptr,
			null // env
		);
	} else version(Windows) {
		wchar[2048] filename;
		auto len = GetModuleFileNameW(null, filename.ptr, cast(DWORD) filename.length);
		if(len == 0 || len == filename.length)
			throw new Exception("could not get process name to start helper server");

		STARTUPINFOW startupInfo;
		startupInfo.cb = cast(DWORD) startupInfo.sizeof;
		PROCESS_INFORMATION processInfo;

		import std.utf;

		// I *MIGHT* need to run it as a new job or a service...
		auto ret = CreateProcessW(
			filename.ptr,
			toUTF16z(arg),
			null, // process attributes
			null, // thread attributes
			false, // inherit handles
			0, // creation flags
			null, // environment
			null, // working directory
			&startupInfo,
			&processInfo
		);

		if(!ret)
			throw new Exception("create process failed");

		// when done with those, if we set them
		/*
		CloseHandle(hStdInput);
		CloseHandle(hStdOutput);
		CloseHandle(hStdError);
		*/

	} else static assert(0, "Websocket server not implemented on this system yet (email me, i can prolly do it if you need it)");
}

// template for laziness

void runEventServer()() {
	runAddonServer("/tmp/arsd_cgi_event_server", new EventSourceServerImplementation());
}

void runTimerServer()() {
	runAddonServer("/tmp/arsd_scheduled_job_server", new ScheduledJobServerImplementation());
}

void runSessionServer()() {
	runAddonServer("/tmp/arsd_session_server", new BasicDataServerImplementation());
}

version(Posix) {
	alias LocalServerConnectionHandle = int;
	alias CgiConnectionHandle = int;
	alias SocketConnectionHandle = int;

	enum INVALID_CGI_CONNECTION_HANDLE = -1;
} else version(Windows) {
	alias LocalServerConnectionHandle = HANDLE;
	version(embedded_httpd_threads) {
		alias CgiConnectionHandle = SOCKET;
		enum INVALID_CGI_CONNECTION_HANDLE = INVALID_SOCKET;
	} else version(fastcgi) {
		alias CgiConnectionHandle = void*; // Doesn't actually work! But I don't want compile to fail pointlessly at this point.
		enum INVALID_CGI_CONNECTION_HANDLE = null;
	} else version(scgi) {
		alias CgiConnectionHandle = SOCKET;
		enum INVALID_CGI_CONNECTION_HANDLE = INVALID_SOCKET;
	} else { /* version(plain_cgi) */
		alias CgiConnectionHandle = HANDLE;
		enum INVALID_CGI_CONNECTION_HANDLE = null;
	}
	alias SocketConnectionHandle = SOCKET;
}

version(with_addon_servers_connections)
LocalServerConnectionHandle openLocalServerConnection()(string name, string arg) {
	version(Posix) {
		import core.sys.posix.unistd;
		import core.sys.posix.sys.un;

		int sock = socket(AF_UNIX, SOCK_STREAM, 0);
		if(sock == -1)
			throw new Exception("socket " ~ to!string(errno));

		scope(failure)
			close(sock);

		cloexec(sock);

		// add-on server processes are assumed to be local, and thus will
		// use unix domain sockets. Besides, I want to pass sockets to them,
		// so it basically must be local (except for the session server, but meh).
		sockaddr_un addr;
		addr.sun_family = AF_UNIX;
		version(linux) {
			// on linux, we will use the abstract namespace
			addr.sun_path[0] = 0;
			addr.sun_path[1 .. name.length + 1] = cast(typeof(addr.sun_path[])) name[];
		} else {
			// but otherwise, just use a file cuz we must.
			addr.sun_path[0 .. name.length] = cast(typeof(addr.sun_path[])) name[];
		}

		bool alreadyTried;

		try_again:

		if(connect(sock, cast(sockaddr*) &addr, addr.sizeof) == -1) {
			if(!alreadyTried && errno == ECONNREFUSED) {
				// try auto-spawning the server, then attempt connection again
				startAddonServer(arg);
				import core.thread;
				Thread.sleep(50.msecs);
				alreadyTried = true;
				goto try_again;
			} else
				throw new Exception("connect " ~ to!string(errno));
		}

		return sock;
	} else version(Windows) {
		return null; // FIXME
	}
}

version(with_addon_servers_connections)
void closeLocalServerConnection(LocalServerConnectionHandle handle) {
	version(Posix) {
		import core.sys.posix.unistd;
		close(handle);
	} else version(Windows)
		CloseHandle(handle);
}

version(with_addon_servers)
// copied from the web and ported from C
// see https://stackoverflow.com/questions/2358684/can-i-share-a-file-descriptor-to-another-process-on-linux-or-are-they-local-to-t
ssize_t write_fd(int fd, void *ptr, size_t nbytes, int sendfd) {
	msghdr msg;
	iovec[1] iov;

	version(OSX) {
		//msg.msg_accrights = cast(cattr_t) &sendfd;
		//msg.msg_accrightslen = int.sizeof;
	} else version(Android) {
	} else {
		union ControlUnion {
			cmsghdr cm;
			char[CMSG_SPACE(int.sizeof)] control;
		}

		ControlUnion control_un;
		cmsghdr* cmptr;

		msg.msg_control = control_un.control.ptr;
		msg.msg_controllen = control_un.control.length;

		cmptr = CMSG_FIRSTHDR(&msg);
		cmptr.cmsg_len = CMSG_LEN(int.sizeof);
		cmptr.cmsg_level = SOL_SOCKET;
		cmptr.cmsg_type = SCM_RIGHTS;
		*(cast(int *) CMSG_DATA(cmptr)) = sendfd;
	}

	msg.msg_name = null;
	msg.msg_namelen = 0;

	iov[0].iov_base = ptr;
	iov[0].iov_len = nbytes;
	msg.msg_iov = iov.ptr;
	msg.msg_iovlen = 1;

	return sendmsg(fd, &msg, 0);
}

version(with_addon_servers)
// copied from the web and ported from C
ssize_t read_fd(int fd, void *ptr, size_t nbytes, int *recvfd) {
	msghdr msg;
	iovec[1] iov;
	ssize_t n;
	int newfd;

	version(OSX) {
		//msg.msg_accrights = cast(cattr_t) recvfd;
		//msg.msg_accrightslen = int.sizeof;
	} else version(Android) {
	} else {
		union ControlUnion {
			cmsghdr cm;
			char[CMSG_SPACE(int.sizeof)] control;
		}
		ControlUnion control_un;
		cmsghdr* cmptr;

		msg.msg_control = control_un.control.ptr;
		msg.msg_controllen = control_un.control.length;
	}

	msg.msg_name = null;
	msg.msg_namelen = 0;

	iov[0].iov_base = ptr;
	iov[0].iov_len = nbytes;
	msg.msg_iov = iov.ptr;
	msg.msg_iovlen = 1;

	if ( (n = recvmsg(fd, &msg, 0)) <= 0)
		return n;

	version(OSX) {
		//if(msg.msg_accrightslen != int.sizeof)
			//*recvfd = -1;
	} else version(Android) {
	} else {
		if ( (cmptr = CMSG_FIRSTHDR(&msg)) != null &&
				cmptr.cmsg_len == CMSG_LEN(int.sizeof)) {
			if (cmptr.cmsg_level != SOL_SOCKET)
				throw new Exception("control level != SOL_SOCKET");
			if (cmptr.cmsg_type != SCM_RIGHTS)
				throw new Exception("control type != SCM_RIGHTS");
			*recvfd = *(cast(int *) CMSG_DATA(cmptr));
		} else
			*recvfd = -1;       /* descriptor was not passed */
	}

	return n;
}
/* end read_fd */



import core.stdc.errno;

struct IoOp {
	@disable this();
	@disable this(this);

	/*
		So we want to be able to eventually handle generic sockets too.
	*/

	enum Read = 1;
	enum Write = 2;
	enum Accept = 3;
	enum ReadSocketHandle = 4;

	// Your handler may be called in a different thread than the one that initiated the IO request!
	// It is also possible to have multiple io requests being called simultaneously. Use proper thread safety caution.
	private bool delegate(IoOp*, int) handler; // returns true if you are done and want it to be closed
	private void delegate(IoOp*) closeHandler;
	private void delegate(IoOp*) completeHandler;
	private int internalFd;
	private int operation;
	private int bufferLengthAllocated;
	private int bufferLengthUsed;
	private ubyte[1] internalBuffer; // it can be overallocated!

	ubyte[] allocatedBuffer() return {
		return internalBuffer.ptr[0 .. bufferLengthAllocated];
	}

	ubyte[] usedBuffer() return {
		return allocatedBuffer[0 .. bufferLengthUsed];
	}

	void reset() {
		bufferLengthUsed = 0;
	}

	int fd() {
		return internalFd;
	}
}

IoOp* allocateIoOp(int fd, int operation, int bufferSize, bool delegate(IoOp*, int) handler) {
	import core.stdc.stdlib;

	auto ptr = calloc(IoOp.sizeof + bufferSize, 1);
	if(ptr is null)
		assert(0); // out of memory!

	auto op = cast(IoOp*) ptr;

	op.handler = handler;
	op.internalFd = fd;
	op.operation = operation;
	op.bufferLengthAllocated = bufferSize;
	op.bufferLengthUsed = 0;

	import core.memory;

	GC.addRoot(ptr);

	return op;
}

void freeIoOp(ref IoOp* ptr) {

	import core.memory;
	GC.removeRoot(ptr);

	import core.stdc.stdlib;
	free(ptr);
	ptr = null;
}

version(Posix)
version(with_addon_servers_connections)
void nonBlockingWrite(EventIoServer eis, int connection, const void[] data) {

	//import std.stdio : writeln; writeln(cast(string) data);

	import core.sys.posix.unistd;

	auto ret = write(connection, data.ptr, data.length);
	if(ret != data.length) {
		if(ret == 0 || (ret == -1 && (errno == EPIPE || errno == ETIMEDOUT))) {
			// the file is closed, remove it
			eis.fileClosed(connection);
		} else
			throw new Exception("alas " ~ to!string(ret) ~ " " ~ to!string(errno)); // FIXME
	}
}
version(Windows)
version(with_addon_servers_connections)
void nonBlockingWrite(EventIoServer eis, int connection, const void[] data) {
	// FIXME
}

bool isInvalidHandle(CgiConnectionHandle h) {
	return h == INVALID_CGI_CONNECTION_HANDLE;
}

/+
https://docs.microsoft.com/en-us/windows/desktop/api/winsock2/nf-winsock2-wsarecv
https://support.microsoft.com/en-gb/help/181611/socket-overlapped-i-o-versus-blocking-nonblocking-mode
https://stackoverflow.com/questions/18018489/should-i-use-iocps-or-overlapped-wsasend-receive
https://docs.microsoft.com/en-us/windows/desktop/fileio/i-o-completion-ports
https://docs.microsoft.com/en-us/windows/desktop/fileio/createiocompletionport
https://docs.microsoft.com/en-us/windows/desktop/api/mswsock/nf-mswsock-acceptex
https://docs.microsoft.com/en-us/windows/desktop/Sync/waitable-timer-objects
https://docs.microsoft.com/en-us/windows/desktop/api/synchapi/nf-synchapi-setwaitabletimer
https://docs.microsoft.com/en-us/windows/desktop/Sync/using-a-waitable-timer-with-an-asynchronous-procedure-call
https://docs.microsoft.com/en-us/windows/desktop/api/winsock2/nf-winsock2-wsagetoverlappedresult

+/

/++
	You can customize your server by subclassing the appropriate server. Then, register your
	subclass at compile time with the [registerEventIoServer] template, or implement your own
	main function and call it yourself.

	$(TIP If you make your subclass a `final class`, there is a slight performance improvement.)
+/
version(with_addon_servers_connections)
interface EventIoServer {
	bool handleLocalConnectionData(IoOp* op, int receivedFd);
	void handleLocalConnectionClose(IoOp* op);
	void handleLocalConnectionComplete(IoOp* op);
	void wait_timeout();
	void fileClosed(int fd);

	void epoll_fd(int fd);
}

// the sink should buffer it
private void serialize(T)(scope void delegate(scope ubyte[]) sink, T t) {
	static if(is(T == struct)) {
		foreach(member; __traits(allMembers, T))
			serialize(sink, __traits(getMember, t, member));
	} else static if(is(T : int)) {
		// no need to think of endianness just because this is only used
		// for local, same-machine stuff anyway. thanks private lol
		sink((cast(ubyte*) &t)[0 .. t.sizeof]);
	} else static if(is(T == string) || is(T : const(ubyte)[])) {
		// these are common enough to optimize
		int len = cast(int) t.length; // want length consistent size tho, in case 32 bit program sends to 64 bit server, etc.
		sink((cast(ubyte*) &len)[0 .. int.sizeof]);
		sink(cast(ubyte[]) t[]);
	} else static if(is(T : A[], A)) {
		// generic array is less optimal but still prolly ok
		int len = cast(int) t.length;
		sink((cast(ubyte*) &len)[0 .. int.sizeof]);
		foreach(item; t)
			serialize(sink, item);
	} else static assert(0, T.stringof);
}

// all may be stack buffers, so use cautio
private void deserialize(T)(scope ubyte[] delegate(int sz) get, scope void delegate(T) dg) {
	static if(is(T == struct)) {
		T t;
		foreach(member; __traits(allMembers, T))
			deserialize!(typeof(__traits(getMember, T, member)))(get, (mbr) { __traits(getMember, t, member) = mbr; });
		dg(t);
	} else static if(is(T : int)) {
		// no need to think of endianness just because this is only used
		// for local, same-machine stuff anyway. thanks private lol
		T t;
		auto data = get(t.sizeof);
		t = (cast(T[]) data)[0];
		dg(t);
	} else static if(is(T == string) || is(T : const(ubyte)[])) {
		// these are common enough to optimize
		int len;
		auto data = get(len.sizeof);
		len = (cast(int[]) data)[0];

		/*
		typeof(T[0])[2000] stackBuffer;
		T buffer;

		if(len < stackBuffer.length)
			buffer = stackBuffer[0 .. len];
		else
			buffer = new T(len);

		data = get(len * typeof(T[0]).sizeof);
		*/

		T t = cast(T) get(len * cast(int) typeof(T.init[0]).sizeof);

		dg(t.idup);
	} else static if(is(T == E[], E)) {
		T t;
		int len;
		auto data = get(len.sizeof);
		len = (cast(int[]) data)[0];
		t.length = len;
		foreach(ref e; t) {
			deserialize!E(get, (ele) { e = ele; });
		}
		dg(t);
	} else static assert(0, T.stringof);
}

unittest {
	serialize((ubyte[] b) {
		deserialize!int( sz => b[0 .. sz], (t) { assert(t == 1); });
	}, 1);
	serialize((ubyte[] b) {
		deserialize!int( sz => b[0 .. sz], (t) { assert(t == 56674); });
	}, 56674);
	ubyte[1000] buffer;
	int bufferPoint;
	void add(scope ubyte[] b) {
		buffer[bufferPoint ..  bufferPoint + b.length] = b[];
		bufferPoint += b.length;
	}
	ubyte[] get(int sz) {
		auto b = buffer[bufferPoint .. bufferPoint + sz];
		bufferPoint += sz;
		return b;
	}
	serialize(&add, "test here");
	bufferPoint = 0;
	deserialize!string(&get, (t) { assert(t == "test here"); });
	bufferPoint = 0;

	struct Foo {
		int a;
		ubyte c;
		string d;
	}
	serialize(&add, Foo(403, 37, "amazing"));
	bufferPoint = 0;
	deserialize!Foo(&get, (t) {
		assert(t.a == 403);
		assert(t.c == 37);
		assert(t.d == "amazing");
	});
	bufferPoint = 0;
}

/*
	Here's the way the RPC interface works:

	You define the interface that lists the functions you can call on the remote process.
	The interface may also have static methods for convenience. These forward to a singleton
	instance of an auto-generated class, which actually sends the args over the pipe.

	An impl class actually implements it. A receiving server deserializes down the pipe and
	calls methods on the class.

	I went with the interface to get some nice compiler checking and documentation stuff.

	I could have skipped the interface and just implemented it all from the server class definition
	itself, but then the usage may call the method instead of rpcing it; I just like having the user
	interface and the implementation separate so you aren't tempted to `new impl` to call the methods.


	I fiddled with newlines in the mixin string to ensure the assert line numbers matched up to the source code line number. Idk why dmd didn't do this automatically, but it was important to me.

	Realistically though the bodies would just be
		connection.call(this.mangleof, args...) sooooo.

	FIXME: overloads aren't supported
*/

/// Base for storing sessions in an array. Exists primarily for internal purposes and you should generally not use this.
interface SessionObject {}

private immutable void delegate(string[])[string] scheduledJobHandlers;
private immutable void delegate(string[])[string] websocketServers;

mixin template ImplementRpcClientInterface(T, string serverPath, string cmdArg) {
	static import std.traits;

	// derivedMembers on an interface seems to give exactly what I want: the virtual functions we need to implement. so I am just going to use it directly without more filtering.
	static foreach(idx, member; __traits(derivedMembers, T)) {
	static if(__traits(isVirtualMethod, __traits(getMember, T, member)))
		mixin( q{
		std.traits.ReturnType!(__traits(getMember, T, member))
		} ~ member ~ q{(std.traits.Parameters!(__traits(getMember, T, member)) params)
		{
			SerializationBuffer buffer;
			auto i = cast(ushort) idx;
			serialize(&buffer.sink, i);
			serialize(&buffer.sink, __traits(getMember, T, member).mangleof);
			foreach(param; params)
				serialize(&buffer.sink, param);

			auto sendable = buffer.sendable;

			version(Posix) {{
				auto ret = send(connectionHandle, sendable.ptr, sendable.length, 0);

				if(ret == -1) {
					throw new Exception("send returned -1, errno: " ~ to!string(errno));
				} else if(ret == 0) {
					throw new Exception("Connection to addon server lost");
				} if(ret < sendable.length)
					throw new Exception("Send failed to send all");
				assert(ret == sendable.length);
			}} // FIXME Windows impl

			static if(!is(typeof(return) == void)) {
				// there is a return value; we need to wait for it too
				version(Posix) {
					ubyte[3000] revBuffer;
					auto ret = recv(connectionHandle, revBuffer.ptr, revBuffer.length, 0);
					auto got = revBuffer[0 .. ret];

					int dataLocation;
					ubyte[] grab(int sz) {
						auto dataLocation1 = dataLocation;
						dataLocation += sz;
						return got[dataLocation1 .. dataLocation];
					}

					typeof(return) retu;
					deserialize!(typeof(return))(&grab, (a) { retu = a; });
					return retu;
				} else {
					// FIXME Windows impl
					return typeof(return).init;
				}

			}
		}});
	}

	private static typeof(this) singletonInstance;
	private LocalServerConnectionHandle connectionHandle;

	static typeof(this) connection() {
		if(singletonInstance is null) {
			singletonInstance = new typeof(this)();
			singletonInstance.connect();
		}
		return singletonInstance;
	}

	void connect() {
		connectionHandle = openLocalServerConnection(serverPath, cmdArg);
	}

	void disconnect() {
		closeLocalServerConnection(connectionHandle);
	}
}

void dispatchRpcServer(Interface, Class)(Class this_, ubyte[] data, int fd) if(is(Class : Interface)) {
	ushort calledIdx;
	string calledFunction;

	int dataLocation;
	ubyte[] grab(int sz) {
		if(sz == 0) assert(0);
		auto d = data[dataLocation .. dataLocation + sz];
		dataLocation += sz;
		return d;
	}

	again:

	deserialize!ushort(&grab, (a) { calledIdx = a; });
	deserialize!string(&grab, (a) { calledFunction = a; });

	import std.traits;

	sw: switch(calledIdx) {
		foreach(idx, memberName; __traits(derivedMembers, Interface))
		static if(__traits(isVirtualMethod, __traits(getMember, Interface, memberName))) {
			case idx:
				assert(calledFunction == __traits(getMember, Interface, memberName).mangleof);

				Parameters!(__traits(getMember, Interface, memberName)) params;
				foreach(ref param; params)
					deserialize!(typeof(param))(&grab, (a) { param = a; });

				static if(is(ReturnType!(__traits(getMember, Interface, memberName)) == void)) {
					__traits(getMember, this_, memberName)(params);
				} else {
					auto ret = __traits(getMember, this_, memberName)(params);
					SerializationBuffer buffer;
					serialize(&buffer.sink, ret);

					auto sendable = buffer.sendable;

					version(Posix) {
						auto r = send(fd, sendable.ptr, sendable.length, 0);
						if(r == -1) {
							throw new Exception("send returned -1, errno: " ~ to!string(errno));
						} else if(r == 0) {
							throw new Exception("Connection to addon client lost");
						} if(r < sendable.length)
							throw new Exception("Send failed to send all");

					} // FIXME Windows impl
				}
			break sw;
		}
		default: assert(0);
	}

	if(dataLocation != data.length)
		goto again;
}


private struct SerializationBuffer {
	ubyte[2048] bufferBacking;
	int bufferLocation;
	void sink(scope ubyte[] data) {
		bufferBacking[bufferLocation .. bufferLocation + data.length] = data[];
		bufferLocation += data.length;
	}

	ubyte[] sendable() return {
		return bufferBacking[0 .. bufferLocation];
	}
}

/*
	FIXME:
		add a version command line arg
		version data in the library
		management gui as external program

		at server with event_fd for each run
		use .mangleof in the at function name

		i think the at server will have to:
			pipe args to the child
			collect child output for logging
			get child return value for logging

			on windows timers work differently. idk how to best combine with the io stuff.

			will have to have dump and restore too, so i can restart without losing stuff.
*/

/++
	A convenience object for talking to the [BasicDataServer] from a higher level.
	See: [Cgi.getSessionObject].

	You pass it a `Data` struct describing the data you want saved in the session.
	Then, this class will generate getter and setter properties that allow access
	to that data.

	Note that each load and store will be done as-accessed; it doesn't front-load
	mutable data nor does it batch updates out of fear of read-modify-write race
	conditions. (In fact, right now it does this for everything, but in the future,
	I might batch load `immutable` members of the Data struct.)

	At some point in the future, I might also let it do different backends, like
	a client-side cookie store too, but idk.

	Note that the plain-old-data members of your `Data` struct are wrapped by this
	interface via a static foreach to make property functions.

	See_Also: [MockSession]
+/
interface Session(Data) : SessionObject {
	@property string sessionId() const;

	/++
		Starts a new session. Note that a session is also
		implicitly started as soon as you write data to it,
		so if you need to alter these parameters from their
		defaults, be sure to explicitly call this BEFORE doing
		any writes to session data.

		Params:
			idleLifetime = How long, in seconds, the session
			should remain in memory when not being read from
			or written to. The default is one day.

			NOT IMPLEMENTED

			useExtendedLifetimeCookie = The session ID is always
			stored in a HTTP cookie, and by default, that cookie
			is discarded when the user closes their browser.

			But if you set this to true, it will use a non-perishable
			cookie for the given idleLifetime.

			NOT IMPLEMENTED
	+/
	void start(int idleLifetime = 2600 * 24, bool useExtendedLifetimeCookie = false);

	/++
		Regenerates the session ID and updates the associated
		cookie.

		This is also your chance to change immutable data
		(not yet implemented).
	+/
	void regenerateId();

	/++
		Terminates this session, deleting all saved data.
	+/
	void terminate();

	/++
		Plain-old-data members of your `Data` struct are wrapped here via
		the property getters and setters.

		If the member is a non-string array, it returns a magical array proxy
		object which allows for atomic appends and replaces via overloaded operators.
		You can slice this to get a range representing a $(B const) view of the array.
		This is to protect you against read-modify-write race conditions.
	+/
	static foreach(memberName; __traits(allMembers, Data))
		static if(is(typeof(__traits(getMember, Data, memberName))))
		mixin(q{
			@property inout(typeof(__traits(getMember, Data, memberName))) } ~ memberName ~ q{ () inout;
			@property typeof(__traits(getMember, Data, memberName)) } ~ memberName ~ q{ (typeof(__traits(getMember, Data, memberName)) value);
		});

}

/++
	An implementation of [Session] that works on real cgi connections utilizing the
	[BasicDataServer].

	As opposed to a [MockSession] which is made for testing purposes.

	You will not construct one of these directly. See [Cgi.getSessionObject] instead.
+/
class BasicDataServerSession(Data) : Session!Data {
	private Cgi cgi;
	private string sessionId_;

	public @property string sessionId() const {
		return sessionId_;
	}

	protected @property string sessionId(string s) {
		return this.sessionId_ = s;
	}

	private this(Cgi cgi) {
		this.cgi = cgi;
		if(auto ptr = "sessionId" in cgi.cookies)
			sessionId = (*ptr).length ? *ptr : null;
	}

	void start(int idleLifetime = 2600 * 24, bool useExtendedLifetimeCookie = false) {
		assert(sessionId is null);

		// FIXME: what if there is a session ID cookie, but no corresponding session on the server?

		import std.random, std.conv;
		sessionId = to!string(uniform(1, long.max));

		BasicDataServer.connection.createSession(sessionId, idleLifetime);
		setCookie();
	}

	protected void setCookie() {
		cgi.setCookie(
			"sessionId", sessionId,
			0 /* expiration */,
			"/" /* path */,
			null /* domain */,
			true /* http only */,
			cgi.https /* if the session is started on https, keep it there, otherwise, be flexible */);
	}

	void regenerateId() {
		if(sessionId is null) {
			start();
			return;
		}
		import std.random, std.conv;
		auto oldSessionId = sessionId;
		sessionId = to!string(uniform(1, long.max));
		BasicDataServer.connection.renameSession(oldSessionId, sessionId);
		setCookie();
	}

	void terminate() {
		BasicDataServer.connection.destroySession(sessionId);
		sessionId = null;
		setCookie();
	}

	static foreach(memberName; __traits(allMembers, Data))
		static if(is(typeof(__traits(getMember, Data, memberName))))
		mixin(q{
			@property inout(typeof(__traits(getMember, Data, memberName))) } ~ memberName ~ q{ () inout {
				if(sessionId is null)
					return typeof(return).init;

				import std.traits;
				auto v = BasicDataServer.connection.getSessionData(sessionId, fullyQualifiedName!Data ~ "." ~ memberName);
				if(v.length == 0)
					return typeof(return).init;
				import std.conv;
				// why this cast? to doesn't like being given an inout argument. so need to do it without that, then
				// we need to return it and that needed the cast. It should be fine since we basically respect constness..
				// basically. Assuming the session is POD this should be fine.
				return cast(typeof(return)) to!(typeof(__traits(getMember, Data, memberName)))(v);
			}
			@property typeof(__traits(getMember, Data, memberName)) } ~ memberName ~ q{ (typeof(__traits(getMember, Data, memberName)) value) {
				if(sessionId is null)
					start();
				import std.conv;
				import std.traits;
				BasicDataServer.connection.setSessionData(sessionId, fullyQualifiedName!Data ~ "." ~ memberName, to!string(value));
				return value;
			}
		});
}

/++
	A mock object that works like the real session, but doesn't actually interact with any actual database or http connection.
	Simply stores the data in its instance members.
+/
class MockSession(Data) : Session!Data {
	pure {
		@property string sessionId() const { return "mock"; }
		void start(int idleLifetime = 2600 * 24, bool useExtendedLifetimeCookie = false) {}
		void regenerateId() {}
		void terminate() {}

		private Data store_;

		static foreach(memberName; __traits(allMembers, Data))
			static if(is(typeof(__traits(getMember, Data, memberName))))
			mixin(q{
				@property inout(typeof(__traits(getMember, Data, memberName))) } ~ memberName ~ q{ () inout {
					return __traits(getMember, store_, memberName);
				}
				@property typeof(__traits(getMember, Data, memberName)) } ~ memberName ~ q{ (typeof(__traits(getMember, Data, memberName)) value) {
					return __traits(getMember, store_, memberName) = value;
				}
			});
	}
}

/++
	Direct interface to the basic data add-on server. You can
	typically use [Cgi.getSessionObject] as a more convenient interface.
+/
version(with_addon_servers_connections)
interface BasicDataServer {
	///
	void createSession(string sessionId, int lifetime);
	///
	void renewSession(string sessionId, int lifetime);
	///
	void destroySession(string sessionId);
	///
	void renameSession(string oldSessionId, string newSessionId);

	///
	void setSessionData(string sessionId, string dataKey, string dataValue);
	///
	string getSessionData(string sessionId, string dataKey);

	///
	static BasicDataServerConnection connection() {
		return BasicDataServerConnection.connection();
	}
}

version(with_addon_servers_connections)
class BasicDataServerConnection : BasicDataServer {
	mixin ImplementRpcClientInterface!(BasicDataServer, "/tmp/arsd_session_server", "--session-server");
}

version(with_addon_servers)
final class BasicDataServerImplementation : BasicDataServer, EventIoServer {

	void createSession(string sessionId, int lifetime) {
		sessions[sessionId.idup] = Session(lifetime);
	}
	void destroySession(string sessionId) {
		sessions.remove(sessionId);
	}
	void renewSession(string sessionId, int lifetime) {
		sessions[sessionId].lifetime = lifetime;
	}
	void renameSession(string oldSessionId, string newSessionId) {
		sessions[newSessionId.idup] = sessions[oldSessionId];
		sessions.remove(oldSessionId);
	}
	void setSessionData(string sessionId, string dataKey, string dataValue) {
		if(sessionId !in sessions)
			createSession(sessionId, 3600); // FIXME?
		sessions[sessionId].values[dataKey.idup] = dataValue.idup;
	}
	string getSessionData(string sessionId, string dataKey) {
		if(auto session = sessionId in sessions) {
			if(auto data = dataKey in (*session).values)
				return *data;
			else
				return null; // no such data

		} else {
			return null; // no session
		}
	}


	protected:

	struct Session {
		int lifetime;

		string[string] values;
	}

	Session[string] sessions;

	bool handleLocalConnectionData(IoOp* op, int receivedFd) {
		auto data = op.usedBuffer;
		dispatchRpcServer!BasicDataServer(this, data, op.fd);
		return false;
	}

	void handleLocalConnectionClose(IoOp* op) {} // doesn't really matter, this is a fairly stateless go
	void handleLocalConnectionComplete(IoOp* op) {} // again, irrelevant
	void wait_timeout() {}
	void fileClosed(int fd) {} // stateless so irrelevant
	void epoll_fd(int fd) {}
}

/++
	See [schedule] to make one of these. You then call one of the methods here to set it up:

	---
		schedule!fn(args).at(DateTime(2019, 8, 7, 12, 00, 00)); // run the function at August 7, 2019, 12 noon UTC
		schedule!fn(args).delay(6.seconds); // run it after waiting 6 seconds
		schedule!fn(args).asap(); // run it in the background as soon as the event loop gets around to it
	---
+/
version(with_addon_servers_connections)
struct ScheduledJobHelper {
	private string func;
	private string[] args;
	private bool consumed;

	private this(string func, string[] args) {
		this.func = func;
		this.args = args;
	}

	~this() {
		assert(consumed);
	}

	/++
		Schedules the job to be run at the given time.
	+/
	void at(DateTime when, immutable TimeZone timezone = UTC()) {
		consumed = true;

		auto conn = ScheduledJobServerConnection.connection;
		import std.file;
		auto st = SysTime(when, timezone);
		auto jobId = conn.scheduleJob(1, cast(int) st.toUnixTime(), thisExePath, func, args);
	}

	/++
		Schedules the job to run at least after the specified delay.
	+/
	void delay(Duration delay) {
		consumed = true;

		auto conn = ScheduledJobServerConnection.connection;
		import std.file;
		auto jobId = conn.scheduleJob(0, cast(int) delay.total!"seconds", thisExePath, func, args);
	}

	/++
		Runs the job in the background ASAP.

		$(NOTE It may run in a background thread. Don't segfault!)
	+/
	void asap() {
		consumed = true;

		auto conn = ScheduledJobServerConnection.connection;
		import std.file;
		auto jobId = conn.scheduleJob(0, 1, thisExePath, func, args);
	}

	/+
	/++
		Schedules the job to recur on the given pattern.
	+/
	void recur(string spec) {

	}
	+/
}

/++
	First step to schedule a job on the scheduled job server.

	The scheduled job needs to be a top-level function that doesn't read any
	variables from outside its arguments because it may be run in a new process,
	without any context existing later.

	You MUST set details on the returned object to actually do anything!
+/
template schedule(alias fn, T...) if(is(typeof(fn) == function)) {
	///
	ScheduledJobHelper schedule(T args) {
		// this isn't meant to ever be called, but instead just to
		// get the compiler to type check the arguments passed for us
		auto sample = delegate() {
			fn(args);
		};
		string[] sargs;
		foreach(arg; args)
			sargs ~= to!string(arg);
		return ScheduledJobHelper(fn.mangleof, sargs);
	}

	shared static this() {
		scheduledJobHandlers[fn.mangleof] = delegate(string[] sargs) {
			import std.traits;
			Parameters!fn args;
			foreach(idx, ref arg; args)
				arg = to!(typeof(arg))(sargs[idx]);
			fn(args);
		};
	}
}

///
interface ScheduledJobServer {
	/// Use the [schedule] function for a higher-level interface.
	int scheduleJob(int whenIs, int when, string executable, string func, string[] args);
	///
	void cancelJob(int jobId);
}

version(with_addon_servers_connections)
class ScheduledJobServerConnection : ScheduledJobServer {
	mixin ImplementRpcClientInterface!(ScheduledJobServer, "/tmp/arsd_scheduled_job_server", "--timer-server");
}

version(with_addon_servers)
final class ScheduledJobServerImplementation : ScheduledJobServer, EventIoServer {
	// FIXME: we need to handle SIGCHLD in this somehow
	// whenIs is 0 for relative, 1 for absolute
	protected int scheduleJob(int whenIs, int when, string executable, string func, string[] args) {
		auto nj = nextJobId;
		nextJobId++;

		version(linux) {
			import core.sys.linux.timerfd;
			import core.sys.linux.epoll;
			import core.sys.posix.unistd;


			auto fd = timerfd_create(CLOCK_REALTIME, TFD_NONBLOCK | TFD_CLOEXEC);
			if(fd == -1)
				throw new Exception("fd timer create failed");

			foreach(ref arg; args)
				arg = arg.idup;
			auto job = Job(executable.idup, func.idup, .dup(args), fd, nj);

			itimerspec value;
			value.it_value.tv_sec = when;
			value.it_value.tv_nsec = 0;

			value.it_interval.tv_sec = 0;
			value.it_interval.tv_nsec = 0;

			if(timerfd_settime(fd, whenIs == 1 ? TFD_TIMER_ABSTIME : 0, &value, null) == -1)
				throw new Exception("couldn't set fd timer");

			auto op = allocateIoOp(fd, IoOp.Read, 16, (IoOp* op, int fd) {
				jobs.remove(nj);
				epoll_ctl(epoll_fd, EPOLL_CTL_DEL, fd, null);
				close(fd);


				spawnProcess([job.executable, "--timed-job", job.func] ~ job.args);

				return true;
			});
			scope(failure)
				freeIoOp(op);

			epoll_event ev;
			ev.events = EPOLLIN | EPOLLET;
			ev.data.ptr = op;
			if(epoll_ctl(epoll_fd, EPOLL_CTL_ADD, fd, &ev) == -1)
				throw new Exception("epoll_ctl " ~ to!string(errno));

			jobs[nj] = job;
			return nj;
		} else assert(0);
	}

	protected void cancelJob(int jobId) {
		version(linux) {
			auto job = jobId in jobs;
			if(job is null)
				return;

			jobs.remove(jobId);

			version(linux) {
				import core.sys.linux.timerfd;
				import core.sys.linux.epoll;
				import core.sys.posix.unistd;
				epoll_ctl(epoll_fd, EPOLL_CTL_DEL, job.timerfd, null);
				close(job.timerfd);
			}
		}
		jobs.remove(jobId);
	}

	int nextJobId = 1;
	static struct Job {
		string executable;
		string func;
		string[] args;
		int timerfd;
		int id;
	}
	Job[int] jobs;


	// event io server methods below

	bool handleLocalConnectionData(IoOp* op, int receivedFd) {
		auto data = op.usedBuffer;
		dispatchRpcServer!ScheduledJobServer(this, data, op.fd);
		return false;
	}

	void handleLocalConnectionClose(IoOp* op) {} // doesn't really matter, this is a fairly stateless go
	void handleLocalConnectionComplete(IoOp* op) {} // again, irrelevant
	void wait_timeout() {}
	void fileClosed(int fd) {} // stateless so irrelevant

	int epoll_fd_;
	void epoll_fd(int fd) {this.epoll_fd_ = fd; }
	int epoll_fd() { return epoll_fd_; }
}

/++
	History:
		Added January 6, 2019
+/
version(with_addon_servers_connections)
interface EventSourceServer {
	/++
		sends this cgi request to the event server so it will be fed events. You should not do anything else with the cgi object after this.

		See_Also:
			[sendEvent]

		Bugs:
			Not implemented on Windows!

		History:
			Officially stabilised on November 23, 2023 (dub v11.4). It actually worked pretty well in its original design.
	+/
	public static void adoptConnection(Cgi cgi, in char[] eventUrl) {
		/*
			If lastEventId is missing or empty, you just get new events as they come.

			If it is set from something else, it sends all since then (that are still alive)
			down the pipe immediately.

			The reason it can come from the header is that's what the standard defines for
			browser reconnects. The reason it can come from a query string is just convenience
			in catching up in a user-defined manner.

			The reason the header overrides the query string is if the browser tries to reconnect,
			it will send the header AND the query (it reconnects to the same url), so we just
			want to do the restart thing.

			Note that if you ask for "0" as the lastEventId, it will get ALL still living events.
		*/
		string lastEventId = cgi.lastEventId;
		if(lastEventId.length == 0 && "lastEventId" in cgi.get)
			lastEventId = cgi.get["lastEventId"];

		cgi.setResponseContentType("text/event-stream");
		cgi.write(":\n", false); // to initialize the chunking and send headers before keeping the fd for later
		cgi.flush();

		cgi.closed = true;
		auto s = openLocalServerConnection("/tmp/arsd_cgi_event_server", "--event-server");
		scope(exit)
			closeLocalServerConnection(s);

		version(fastcgi)
			throw new Exception("sending fcgi connections not supported");
		else {
			auto fd = cgi.getOutputFileHandle();
			if(isInvalidHandle(fd))
				throw new Exception("bad fd from cgi!");

			EventSourceServerImplementation.SendableEventConnection sec;
			sec.populate(cgi.responseChunked, eventUrl, lastEventId);

			version(Posix) {
				auto res = write_fd(s, cast(void*) &sec, sec.sizeof, fd);
				assert(res == sec.sizeof);
			} else version(Windows) {
				// FIXME
			}
		}
	}

	/++
		Sends an event to the event server, starting it if necessary. The event server will distribute it to any listening clients, and store it for `lifetime` seconds for any later listening clients to catch up later.

		Params:
			url = A string identifying this event "bucket". Listening clients must also connect to this same string. I called it `url` because I envision it being just passed as the url of the request.
			event = the event type string, which is used in the Javascript addEventListener API on EventSource
			data = the event data. Available in JS as `event.data`.
			lifetime = the amount of time to keep this event for replaying on the event server.

		Bugs:
			Not implemented on Windows!

		History:
			Officially stabilised on November 23, 2023 (dub v11.4). It actually worked pretty well in its original design.
	+/
	public static void sendEvent(string url, string event, string data, int lifetime) {
		EventSourceServerImplementation.SendableEvent sev;
		sev.populate(url, event, data, lifetime);

		auto s = openLocalServerConnection("/tmp/arsd_cgi_event_server", "--event-server");
		scope(exit)
			closeLocalServerConnection(s);

		version(Posix) {
			auto ret = send(s, &sev, sev.sizeof, 0);
			assert(ret == sev.sizeof);
		} else version(Windows) {
			// FIXME
		}
	}

	/++
		Messages sent to `url` will also be sent to anyone listening on `forwardUrl`.

		See_Also: [disconnect]
	+/
	void connect(string url, string forwardUrl);

	/++
		Disconnects `forwardUrl` from `url`

		See_Also: [connect]
	+/
	void disconnect(string url, string forwardUrl);
}

///
version(with_addon_servers)
final class EventSourceServerImplementation : EventSourceServer, EventIoServer {

	protected:

	void connect(string url, string forwardUrl) {
		pipes[url] ~= forwardUrl;
	}
	void disconnect(string url, string forwardUrl) {
		auto t = url in pipes;
		if(t is null)
			return;
		foreach(idx, n; (*t))
			if(n == forwardUrl) {
				(*t)[idx] = (*t)[$-1];
				(*t) = (*t)[0 .. $-1];
				break;
			}
	}

	bool handleLocalConnectionData(IoOp* op, int receivedFd) {
		if(receivedFd != -1) {
			//writeln("GOT FD ", receivedFd, " -- ", op.usedBuffer);

			//core.sys.posix.unistd.write(receivedFd, "hello".ptr, 5);

			SendableEventConnection* got = cast(SendableEventConnection*) op.usedBuffer.ptr;

			auto url = got.url.idup;
			eventConnectionsByUrl[url] ~= EventConnection(receivedFd, got.responseChunked > 0 ? true : false);

			// FIXME: catch up on past messages here
		} else {
			auto data = op.usedBuffer;
			auto event = cast(SendableEvent*) data.ptr;

			if(event.magic == 0xdeadbeef) {
				handleInputEvent(event);

				if(event.url in pipes)
				foreach(pipe; pipes[event.url]) {
					event.url = pipe;
					handleInputEvent(event);
				}
			} else {
				dispatchRpcServer!EventSourceServer(this, data, op.fd);
			}
		}
		return false;
	}
	void handleLocalConnectionClose(IoOp* op) {
		fileClosed(op.fd);
	}
	void handleLocalConnectionComplete(IoOp* op) {}

	void wait_timeout() {
		// just keeping alive
		foreach(url, connections; eventConnectionsByUrl)
		foreach(connection; connections)
			if(connection.needsChunking)
				nonBlockingWrite(this, connection.fd, "1b\r\nevent: keepalive\ndata: ok\n\n\r\n");
			else
				nonBlockingWrite(this, connection.fd, "event: keepalive\ndata: ok\n\n\r\n");
	}

	void fileClosed(int fd) {
		outer: foreach(url, ref connections; eventConnectionsByUrl) {
			foreach(idx, conn; connections) {
				if(fd == conn.fd) {
					connections[idx] = connections[$-1];
					connections = connections[0 .. $ - 1];
					continue outer;
				}
			}
		}
	}

	void epoll_fd(int fd) {}


	private:


	struct SendableEventConnection {
		ubyte responseChunked;

		int urlLength;
		char[256] urlBuffer = 0;

		int lastEventIdLength;
		char[32] lastEventIdBuffer = 0;

		char[] url() return {
			return urlBuffer[0 .. urlLength];
		}
		void url(in char[] u) {
			urlBuffer[0 .. u.length] = u[];
			urlLength = cast(int) u.length;
		}
		char[] lastEventId() return {
			return lastEventIdBuffer[0 .. lastEventIdLength];
		}
		void populate(bool responseChunked, in char[] url, in char[] lastEventId)
		in {
			assert(url.length < this.urlBuffer.length);
			assert(lastEventId.length < this.lastEventIdBuffer.length);
		}
		do {
			this.responseChunked = responseChunked ? 1 : 0;
			this.urlLength = cast(int) url.length;
			this.lastEventIdLength = cast(int) lastEventId.length;

			this.urlBuffer[0 .. url.length] = url[];
			this.lastEventIdBuffer[0 .. lastEventId.length] = lastEventId[];
		}
	}

	struct SendableEvent {
		int magic = 0xdeadbeef;
		int urlLength;
		char[256] urlBuffer = 0;
		int typeLength;
		char[32] typeBuffer = 0;
		int messageLength;
		char[2048 * 4] messageBuffer = 0; // this is an arbitrary limit, it needs to fit comfortably in stack (including in a fiber) and be a single send on the kernel side cuz of the impl... i think this is ok for a unix socket.
		int _lifetime;

		char[] message() return {
			return messageBuffer[0 .. messageLength];
		}
		char[] type() return {
			return typeBuffer[0 .. typeLength];
		}
		char[] url() return {
			return urlBuffer[0 .. urlLength];
		}
		void url(in char[] u) {
			urlBuffer[0 .. u.length] = u[];
			urlLength = cast(int) u.length;
		}
		int lifetime() {
			return _lifetime;
		}

		///
		void populate(string url, string type, string message, int lifetime)
		in {
			assert(url.length < this.urlBuffer.length);
			assert(type.length < this.typeBuffer.length);
			assert(message.length < this.messageBuffer.length);
		}
		do {
			this.urlLength = cast(int) url.length;
			this.typeLength = cast(int) type.length;
			this.messageLength = cast(int) message.length;
			this._lifetime = lifetime;

			this.urlBuffer[0 .. url.length] = url[];
			this.typeBuffer[0 .. type.length] = type[];
			this.messageBuffer[0 .. message.length] = message[];
		}
	}

	struct EventConnection {
		int fd;
		bool needsChunking;
	}

	private EventConnection[][string] eventConnectionsByUrl;
	private string[][string] pipes;

	private void handleInputEvent(scope SendableEvent* event) {
		static int eventId;

		static struct StoredEvent {
			int id;
			string type;
			string message;
			int lifetimeRemaining;
		}

		StoredEvent[][string] byUrl;

		int thisId = ++eventId;

		if(event.lifetime)
			byUrl[event.url.idup] ~= StoredEvent(thisId, event.type.idup, event.message.idup, event.lifetime);

		auto connectionsPtr = event.url in eventConnectionsByUrl;
		EventConnection[] connections;
		if(connectionsPtr is null)
			return;
		else
			connections = *connectionsPtr;

		char[4096] buffer;
		char[] formattedMessage;

		void append(const char[] a) {
			// the 6's here are to leave room for a HTTP chunk header, if it proves necessary
			buffer[6 + formattedMessage.length .. 6 + formattedMessage.length + a.length] = a[];
			formattedMessage = buffer[6 .. 6 + formattedMessage.length + a.length];
		}

		import std.algorithm.iteration;

		if(connections.length) {
			append("id: ");
			append(to!string(thisId));
			append("\n");

			append("event: ");
			append(event.type);
			append("\n");

			foreach(line; event.message.splitter("\n")) {
				append("data: ");
				append(line);
				append("\n");
			}

			append("\n");
		}

		// chunk it for HTTP!
		auto len = toHex(formattedMessage.length);
		buffer[4 .. 6] = "\r\n"[];
		buffer[4 - len.length .. 4] = len[];
		buffer[6 + formattedMessage.length] = '\r';
		buffer[6 + formattedMessage.length + 1] = '\n';

		auto chunkedMessage = buffer[4 - len.length .. 6 + formattedMessage.length +2];
		// done

		// FIXME: send back requests when needed
		// FIXME: send a single ":\n" every 15 seconds to keep alive

		foreach(connection; connections) {
			if(connection.needsChunking) {
				nonBlockingWrite(this, connection.fd, chunkedMessage);
			} else {
				nonBlockingWrite(this, connection.fd, formattedMessage);
			}
		}
	}
}

void runAddonServer(EIS)(string localListenerName, EIS eis) if(is(EIS : EventIoServer)) {
	version(Posix) {

		import core.sys.posix.unistd;
		import core.sys.posix.fcntl;
		import core.sys.posix.sys.un;

		import core.sys.posix.signal;
		signal(SIGPIPE, SIG_IGN);

		static extern(C) void sigchldhandler(int) {
			int status;
			import w = core.sys.posix.sys.wait;
			w.wait(&status);
		}
		signal(SIGCHLD, &sigchldhandler);

		int sock = socket(AF_UNIX, SOCK_STREAM, 0);
		if(sock == -1)
			throw new Exception("socket " ~ to!string(errno));

		scope(failure)
			close(sock);

		cloexec(sock);

		// add-on server processes are assumed to be local, and thus will
		// use unix domain sockets. Besides, I want to pass sockets to them,
		// so it basically must be local (except for the session server, but meh).
		sockaddr_un addr;
		addr.sun_family = AF_UNIX;
		version(linux) {
			// on linux, we will use the abstract namespace
			addr.sun_path[0] = 0;
			addr.sun_path[1 .. localListenerName.length + 1] = cast(typeof(addr.sun_path[])) localListenerName[];
		} else {
			// but otherwise, just use a file cuz we must.
			addr.sun_path[0 .. localListenerName.length] = cast(typeof(addr.sun_path[])) localListenerName[];
		}

		if(bind(sock, cast(sockaddr*) &addr, addr.sizeof) == -1)
			throw new Exception("addon server bind " ~ to!string(errno));

		if(listen(sock, 128) == -1)
			throw new Exception("listen " ~ to!string(errno));

		makeNonBlocking(sock);

		version(linux) {
			import core.sys.linux.epoll;
			auto epoll_fd = epoll_create1(EPOLL_CLOEXEC);
			if(epoll_fd == -1)
				throw new Exception("epoll_create1 " ~ to!string(errno));
			scope(failure)
				close(epoll_fd);
		} else {
			import core.sys.posix.poll;
		}

		version(linux)
		eis.epoll_fd = epoll_fd;

		auto acceptOp = allocateIoOp(sock, IoOp.Read, 0, null);
		scope(exit)
			freeIoOp(acceptOp);

		version(linux) {
			epoll_event ev;
			ev.events = EPOLLIN | EPOLLET;
			ev.data.ptr = acceptOp;
			if(epoll_ctl(epoll_fd, EPOLL_CTL_ADD, sock, &ev) == -1)
				throw new Exception("epoll_ctl " ~ to!string(errno));

			epoll_event[64] events;
		} else {
			pollfd[] pollfds;
			IoOp*[int] ioops;
			pollfds ~= pollfd(sock, POLLIN);
			ioops[sock] = acceptOp;
		}

		import core.time : MonoTime, seconds;

		MonoTime timeout = MonoTime.currTime + 15.seconds;

		while(true) {

			// FIXME: it should actually do a timerfd that runs on any thing that hasn't been run recently

			int timeout_milliseconds = 0; //  -1; // infinite

			timeout_milliseconds = cast(int) (timeout - MonoTime.currTime).total!"msecs";
			if(timeout_milliseconds < 0)
				timeout_milliseconds = 0;

			//writeln("waiting for ", name);

			version(linux) {
				auto nfds = epoll_wait(epoll_fd, events.ptr, events.length, timeout_milliseconds);
				if(nfds == -1) {
					if(errno == EINTR)
						continue;
					throw new Exception("epoll_wait " ~ to!string(errno));
				}
			} else {
				int nfds = poll(pollfds.ptr, cast(int) pollfds.length, timeout_milliseconds);
				size_t lastIdx = 0;
			}

			if(nfds == 0) {
				eis.wait_timeout();
				timeout += 15.seconds;
			}

			foreach(idx; 0 .. nfds) {
				version(linux) {
					auto flags = events[idx].events;
					auto ioop = cast(IoOp*) events[idx].data.ptr;
				} else {
					IoOp* ioop;
					foreach(tidx, thing; pollfds[lastIdx .. $]) {
						if(thing.revents) {
							ioop = ioops[thing.fd];
							lastIdx += tidx + 1;
							break;
						}
					}
				}

				//writeln(flags, " ", ioop.fd);

				void newConnection() {
					// on edge triggering, it is important that we get it all
					while(true) {
						auto size = cast(socklen_t) addr.sizeof;
						auto ns = accept(sock, cast(sockaddr*) &addr, &size);
						if(ns == -1) {
							if(errno == EAGAIN || errno == EWOULDBLOCK) {
								// all done, got it all
								break;
							}
							throw new Exception("accept " ~ to!string(errno));
						}
						cloexec(ns);

						makeNonBlocking(ns);
						auto niop = allocateIoOp(ns, IoOp.ReadSocketHandle, 4096 * 4, &eis.handleLocalConnectionData);
						niop.closeHandler = &eis.handleLocalConnectionClose;
						niop.completeHandler = &eis.handleLocalConnectionComplete;
						scope(failure) freeIoOp(niop);

						version(linux) {
							epoll_event nev;
							nev.events = EPOLLIN | EPOLLET;
							nev.data.ptr = niop;
							if(epoll_ctl(epoll_fd, EPOLL_CTL_ADD, ns, &nev) == -1)
								throw new Exception("epoll_ctl " ~ to!string(errno));
						} else {
							bool found = false;
							foreach(ref pfd; pollfds) {
								if(pfd.fd < 0) {
									pfd.fd = ns;
									found = true;
								}
							}
							if(!found)
								pollfds ~= pollfd(ns, POLLIN);
							ioops[ns] = niop;
						}
					}
				}

				bool newConnectionCondition() {
					version(linux)
						return ioop.fd == sock && (flags & EPOLLIN);
					else
						return pollfds[idx].fd == sock && (pollfds[idx].revents & POLLIN);
				}

				if(newConnectionCondition()) {
					newConnection();
				} else if(ioop.operation == IoOp.ReadSocketHandle) {
					while(true) {
						int in_fd;
						auto got = read_fd(ioop.fd, ioop.allocatedBuffer.ptr, ioop.allocatedBuffer.length, &in_fd);
						if(got == -1) {
							if(errno == EAGAIN || errno == EWOULDBLOCK) {
								// all done, got it all
								if(ioop.completeHandler)
									ioop.completeHandler(ioop);
								break;
							}
							throw new Exception("recv " ~ to!string(errno));
						}

						if(got == 0) {
							if(ioop.closeHandler) {
								ioop.closeHandler(ioop);
								version(linux) {} // nothing needed
								else {
									foreach(ref pfd; pollfds) {
										if(pfd.fd == ioop.fd)
											pfd.fd = -1;
									}
								}
							}
							close(ioop.fd);
							freeIoOp(ioop);
							break;
						}

						ioop.bufferLengthUsed = cast(int) got;
						ioop.handler(ioop, in_fd);
					}
				} else if(ioop.operation == IoOp.Read) {
					while(true) {
						auto got = read(ioop.fd, ioop.allocatedBuffer.ptr, ioop.allocatedBuffer.length);
						if(got == -1) {
							if(errno == EAGAIN || errno == EWOULDBLOCK) {
								// all done, got it all
								if(ioop.completeHandler)
									ioop.completeHandler(ioop);
								break;
							}
							throw new Exception("recv " ~ to!string(ioop.fd) ~ " errno " ~ to!string(errno));
						}

						if(got == 0) {
							if(ioop.closeHandler)
								ioop.closeHandler(ioop);
							close(ioop.fd);
							freeIoOp(ioop);
							break;
						}

						ioop.bufferLengthUsed = cast(int) got;
						if(ioop.handler(ioop, ioop.fd)) {
							close(ioop.fd);
							freeIoOp(ioop);
							break;
						}
					}
				}

				// EPOLLHUP?
			}
		}
	} else version(Windows) {

		// set up a named pipe
		// https://msdn.microsoft.com/en-us/library/windows/desktop/ms724251(v=vs.85).aspx
		// https://docs.microsoft.com/en-us/windows/desktop/api/winsock2/nf-winsock2-wsaduplicatesocketw
		// https://docs.microsoft.com/en-us/windows/desktop/api/winbase/nf-winbase-getnamedpipeserverprocessid

	} else static assert(0);
}

/*
	Session process stuff

	it stores it all. the cgi object has a session object that can grab it

	session may be done in the same process if possible, there is a version
	switch to choose if you want to override.
*/

DispatcherMetadata minimumMetadataFactory(DispatcherDetails)(string urlPrefix, bool rejectFurther, immutable(DispatcherDetails) dd) {
	return new DispatcherMetadata(urlPrefix, rejectFurther);
}

struct DispatcherDefinition(alias dispatchHandler, DispatcherDetails = typeof(null), alias metadataFactoryArg = minimumMetadataFactory!DispatcherDetails) {// if(is(typeof(dispatchHandler("str", Cgi.init, void) == bool))) { // bool delegate(string urlPrefix, Cgi cgi) dispatchHandler;

	alias handler = dispatchHandler;

	string urlPrefix;
	bool rejectFurther;
	immutable(DispatcherDetails) details;

	alias metadataFactory = metadataFactoryArg;
}

class DispatcherMetadata {
	string urlPrefix;
	bool rejectFurther;

	this(string urlPrefix, bool rejectFurther) {
		this.urlPrefix = urlPrefix;
		this.rejectFurther = rejectFurther;
	}

	// FIXME: list runtime endpoints too prolly separately
	string documentation() const { return null; }

	immutable(ApiMethodMetadata[]) allEndpoints() const { return null; }
	immutable(DispatcherMetadata[]) subresources() const { return null; }

	private __gshared DispatcherMetadata[] allMeta_; // populated at startup by standalone shared static ctors
	static immutable(DispatcherMetadata[]) allMeta() {
		return cast(immutable) allMeta_;
	}

	void printInfo(string starting = null) const {
		if(auto d = this.documentation)
			writeln("Docs: ", d.strip);
		foreach(endpoint; this.allEndpoints)
			// FIXME: need the :id if it is a subresource but it goes above
			writeln(endpoint.requestMethod, " ", starting, this.urlPrefix, endpoint.urlName, " (",endpoint.clientParameters,") => ", endpoint.returns);
		foreach(subresource; this.subresources)
			subresource.printInfo(starting ~ "/");
	}

	string toBrowserScriptBinding(bool includeTypes = false, bool isSubresource = false, string baseUrl = null) const { return null; }
	string toDClientBinding(bool isSubresource = false, string baseUrl = null, string baseClassImport = null) const { return null; }

	/++

	+/
	static string typescriptBindings() {
		string s;
		foreach(def; allTsDefinitions) {
			s ~= def;
		}

		foreach(m; DispatcherMetadata.allMeta) {
			s ~= m.toBrowserScriptBinding(true);
		}

		return s;
	}

	/// ditto
	static string dClientBindings() {
		string s;

		foreach(m; DispatcherMetadata.allMeta) {
			s ~= m.toDClientBinding();
		}

		foreach(def; allDDefinitions) {
			s ~= def;
		}

		return s;
	}

	/// ditto
	static string javascriptBindings() {
		string s;

		foreach(m; DispatcherMetadata.allMeta) {
			s ~= m.toBrowserScriptBinding(false);
		}

		return s;
	}
}

struct ApiMethodParameter {
	string dName;
	string name;
	string typeName;
	string delivery;
	bool required;

	string tsName;
	string dClientName;
}

struct ApiMethodReturn {
	bool hasDynamicFields;
	string[] supportedContentTypes;

	string typeName;

	string tsName;
	string dClientName;
}

interface ApiMethodMetadata {
	Cgi.RequestMethod requestMethod() const;
	string dName() const;
	string urlName() const;
	string displayName() const;

	ApiMethodParameter[] clientParameters() const;
	ApiMethodReturn returns() const;
}

private template EnsureSubresourceRegistration(Parent, string urlName, Sub) {
	@(arsd.core.standalone) shared static this() @system {
		ApiMetadataFor!(Parent).subresources_ ~= new ApiMetadataFor!Sub(urlName/*__traits(identifier, Sub)*/, false, true);
	}

	void EnsureSubresourceRegistration() {}
}

// FIXME: subobjects aren't included with the current callFromCgi hack
private class ApiMethodMetadataFor(alias method) : ApiMethodMetadata {
	Cgi.RequestMethod requestMethod() const {
		auto thing = Cgi.RequestMethod.GET;
		foreach(attr; __traits(getAttributes, method))
			static if(is(typeof(attr) == Cgi.RequestMethod))
				thing = attr;
		return thing;
	}
	string dName() const { return __traits(identifier, method); }
	string urlName() const {
		string thing = urlify(dName());

		foreach(attr; __traits(getAttributes, method))
			static if(is(typeof(attr) == UrlName))
				thing = attr.name;

		return thing;
	}
	string displayName() const {
		string thing = beautify(dName());

		foreach(attr; __traits(getAttributes, method))
			static if(is(typeof(attr) == DisplayName))
				thing = attr.name;

		return thing;
	}

	ApiMethodParameter[] clientParameters() const {
		import std.traits;
		ApiMethodParameter[] params;
		static if(is(typeof(method) Params == __parameters)) {
			alias defaults = ParameterDefaults!method;
			foreach(idx, param; Params) {
				ApiMethodParameter p;

				p.dName = __traits(identifier, Params[idx .. idx + 1]);
				p.typeName = param.stringof;
				if(requestMethod == Cgi.RequestMethod.GET)
					p.delivery = "query";
				else
					p.delivery = "body";
				p.name = p.dName;
				foreach(uda; __traits(getAttributes, Params[idx .. idx + 1])) {
					static if(is(typeof(uda) == viaHeader)) {
						p.delivery = "header";
						p.name = uda.headerName;
					}
				}

				p.required = is(defaults[idx] == void);

				p.tsName = tsNameFor!param;
				p.dClientName = dClientNameFor!param;

				params ~= p;
			}
		}
		return params;
	}

	ApiMethodReturn returns() const {
		ApiMethodReturn ret;
		static if(is(typeof(method) R == return)) {
			ret.typeName = R.stringof;// __traits(identifier, R);
			ret.tsName = tsNameFor!R;
			ret.dClientName = dClientNameFor!R;
			// FIXME: error returns too...
		}
		return ret;
	}
}

__gshared string[] allTsDefinitions;
__gshared string[] allDDefinitions;

private template dClientNameFor(T) {
	// FIXME: SysTime, DateTime, etc?
	// FIXME: Nullable, MultipleResponses
	import arsd.jsvar;
	import arsd.dom;
	static if(is(T == var))
		enum dClientNameFor = "var";
	else static if(is(T : Element) || is(T : Document))
		enum dClientNameFor = "string";
	else static if(is(T == string))
		enum dClientNameFor = "string";
	else static if(is(T == enum)) {
		enum dClientNameFor = __traits(identifier, T);
		@(arsd.core.standalone) shared static this() @system {
			string definition = "enum ";
			definition ~= __traits(identifier, T);
			definition ~= " {\n";
			foreach(memberName; __traits(allMembers, T)) {
				definition ~= "\t" ~ memberName ~ " = \"" ~ memberName ~ "\",\n";
			}
			definition ~= "}\n";
			allDDefinitions ~= definition;
		}
	}
	else static if(is(T == MultipleResponses!Ts, Ts...)) {
		string helper() {
			string s = "MultipleResponses!(";
			foreach(t; Ts) {
				s ~= dClientNameFor!t;
				s ~= ",";
			}
			s ~= ")";
			return s;
		}
		enum dClientNameFor = helper();
	}
	else static if(is(T == struct)) {
		enum dClientNameFor = __traits(identifier, T);
		@(arsd.core.standalone) shared static this() @system {
			string definition = "struct ";
			definition ~= __traits(identifier, T);
			definition ~= " {\n";
			foreach(memberName; __traits(allMembers, T)) {
				static if(is(typeof(__traits(getMember, T, memberName).offsetof)))
					definition ~= "\t" ~ dClientNameFor!(typeof(__traits(getMember, T, memberName))) ~ " "~memberName~";\n";
			}
			definition ~= "}\n";
			allDDefinitions ~= definition;
		}
	}
	else static if(is(T == E[], E) || is(T == E[sz], E, size_t sz))
		enum dClientNameFor = dClientNameFor!E ~ "[]";
	else
		enum dClientNameFor = T.stringof;

}

private template tsNameFor(T) {
	// FIXME: SysTime, DateTime, etc?
	// FIXME: Nullable, MultipleResponses
	import arsd.jsvar;
	import arsd.dom;
	static if(is(T == var))
		enum tsNameFor = "any";
	else static if(is(T : Element) || is(T : Document))
		enum tsNameFor = "string";
	else static if(is(T == enum)) {
		enum tsNameFor = __traits(identifier, T);
		@(arsd.core.standalone) shared static this() @system {
			string definition = "enum ";
			definition ~= __traits(identifier, T);
			definition ~= " {\n";
			foreach(memberName; __traits(allMembers, T)) {
				definition ~= "\t" ~ memberName ~ " = \"" ~ memberName ~ "\",\n";
			}
			definition ~= "}\n";
			allTsDefinitions ~= definition;
		}
	} else static if(is(T : bool))
		enum tsNameFor = "boolean";
	else static if(is(T : double))
		enum tsNameFor = "number";
	else static if(is(T == string))
		enum tsNameFor = "string";
	else static if(is(T == MultipleResponses!Ts, Ts...)) {
		string helper() {
			string s;
			foreach(t; Ts) {
				if(s.length)
					s ~= " | ";
				s ~= tsNameFor!t;
			}
			return s;
		}
		enum tsNameFor = helper();
	}
	else static if(is(T == struct)) {
		enum tsNameFor = __traits(identifier, T);
		@(arsd.core.standalone) shared static this() @system {
			string definition = "interface ";
			definition ~= __traits(identifier, T);
			definition ~= " {\n";
			foreach(memberName; __traits(allMembers, T)) {
				static if(is(typeof(__traits(getMember, T, memberName).offsetof)))
					definition ~= "\t" ~ memberName ~ " : " ~ tsNameFor!(typeof(__traits(getMember, T, memberName))) ~ ",\n";
			}
			definition ~= "}\n";
			allTsDefinitions ~= definition;
		}
	}
	else static if(is(T == V[K], K, V))
		enum tsNameFor = "object";
	else static if(is(T == E[], E) || is(T == E[sz], E, size_t sz))
		enum tsNameFor = tsNameFor!E ~ "[]";
	else
		enum tsNameFor = "any";
}

private class ApiMetadata : DispatcherMetadata {
	bool isSubresource;
	this(string urlPrefix, bool rejectFurther, bool isSubresource) {
		this.isSubresource = isSubresource;
		super(urlPrefix, rejectFurther);
	}
	abstract override immutable(ApiMetadata[]) subresources() const;
	override string toDClientBinding(bool isSubresource = false, string baseUrl = "", string baseClassImport = null) const {
		if(baseClassImport is null)
			baseClassImport = "import arsd.http2 : ClientApiObject;\nimport arsd.jsvar : var;";
		string ret;

		ret ~= baseClassImport;
		if(baseClassImport.length)
			ret ~= "\n\n";

		ret ~= "/++\n";
		ret ~= this.documentation;
		ret ~= "+/\n";

		ret ~= "class ";
		ret ~= dName();
		ret ~= " : ClientApiObject {\n";

		if(isSubresource) {
			ret ~= q{
	string _id;
	this(string id, ClientApiObject parent) {
		this._id = id;
		this._parent = parent;
		this();
	}

	private};
		}

		if(true) {
			ret ~= "	this() {
		this.baseUrl = `"~baseUrl~"`;
		this.urlPrefix = `"~this.urlPrefix~"`;
	}\n";
		}

		foreach(endpoint; this.allEndpoints) {
			ret ~= "\n\tFutureHttpResponse!("~  endpoint.returns.dClientName ~ ") " ~ endpoint.dName ~ "(";
			foreach(idx, param; endpoint.clientParameters) {
				if(idx)
					ret ~= ", ";
				// if(!param.required) // FIXME
				ret ~= param.dClientName;
				ret ~= " ";
				ret ~= param.dName;
			}
			ret ~= ")";
			ret ~= " {\n";

			import std.conv;
			ret ~= "\t\treturn typeof(return)(this._doRequest(HttpVerb." ~ to!string(endpoint.requestMethod) ~ ", ";
			if(isSubresource)
				ret ~= "this._id ~ \"/" ~ endpoint.urlName ~ "\", ";
			else
				ret ~= "\"" ~ endpoint.urlName ~ "\", ";
			// FIXME: i also want a prepackaged function to turn a json object into the url encoded thing too.
			// FIXME: if it is a GET the body params should be sent as a url string
/+
                  url += "?";
                  var sp = new URLSearchParams();
                  for(var i in body) {
                    if(Array.isArray(body[i])) {
                      body[i].forEach(function(a) {
                        sp.append(i, a)
                      });
                    } else {
                      sp.append(i, body[i])
                    }
                  }
                  url += sp.toString();

+/
			string headerParams = "makeHeaderParams(";
			string bodyParams = "makeBodyParams(";
			foreach(idx, param; endpoint.clientParameters) {
				if(param.delivery == "header") {
					headerParams ~= "\"" ~ param.name ~ "\", " ~ param.dName ~ ", ";
				} else {
					bodyParams ~= "\"" ~ param.name ~ "\", " ~ param.dName ~ ", ";
				}
			}
			headerParams ~= ")";
			bodyParams ~= ")";

			ret ~= headerParams;
			ret ~= ", ";
			ret ~= bodyParams; // would be nice if this could take a FormData too

			ret ~= "));\n";
			ret ~= "\t}\n";
		}

		// each subresource has a constructor here that returns a helper object of the appropriate type
		foreach(subresource; this.subresources) {
			ret ~= "\n";
			ret ~= "\t" ~ " " ~ subresource.dName ~ " " ~ subresource.urlPrefix ~ "(string id) {\n";
			// of this is a subresource, pass our parent. if we are not, pass ourselves. the "parent" is always the top-level entry point
			ret ~= "\t\treturn new " ~ subresource.dName ~ "(id, " ~ (isSubresource ? "this._parent" : "this") ~ ");\n";
			ret ~= "\t}\n";

		}
		/+
			writeln(endpoint.requestMethod, " ", starting, this.urlPrefix, endpoint.urlName, " (",endpoint.clientParameters,") => ", endpoint.returns);
		foreach(subresource; this.subresources)
			subresource.printInfo(starting ~ "/");
		+/

		ret ~= "}\n\n";

		foreach(subresource; this.subresources) {
			ret ~= subresource.toDClientBinding(true, baseUrl ~ this.urlPrefix, "");
		}


		return ret;
	}
	override string toBrowserScriptBinding(bool includeTypes = false, bool isSubresource = false, string baseUrl = "") const {
		string ret;
		ret ~= "/**\n";
		ret ~= this.documentation;
		ret ~= "*/\n";

		ret ~= "class ";
		ret ~= dName();
		ret ~= " {\n";

		if(isSubresource) {
			ret ~= "\t_parent";
			if(includeTypes)
				ret ~= " : any";
			ret ~= ";\n";
			ret ~= "\t_id";
			if(includeTypes)
				ret ~= " : string";
			ret ~= ";\n";
			ret ~= "\tconstructor(id";
			if(includeTypes)
				ret ~= " : string";
			ret ~= ", parent";
			if(includeTypes)
				ret ~= " : object";
			ret ~= ") {\n";
			ret ~= "\t\tthis._id = id;\n";
			ret ~= "\t\tthis._parent = parent;\n";
			ret ~= "\t}\n";
		} else {
			ret ~= "\tasync doRequest(method";
			if(includeTypes)
				ret ~= " : string";
			ret ~= ", url";
			if(includeTypes)
				ret ~= " : string";
			ret ~= ", headers";
			if(includeTypes)
				ret ~= " : HeadersInit";
			ret ~= ", body";
			if(includeTypes)
				ret ~= " : object) : Promise<any>";
			else
				ret ~= ")";
			ret ~= " {\n";
			ret ~= "\t\t";
			if(includeTypes)
				ret ~= "(headers as any)";
			else
				ret ~= "headers";
			ret ~= "[\"Content-Type\"] = \"application/json\";\n";
			ret ~= "\t\tlet response = await fetch(url, { headers: headers, method: method, body: method == \"GET\" ? undefined : JSON.stringify(body) });\n";
			ret ~= "\t\treturn await response.json();\n";
			ret ~= "\t}\n";
		}

		foreach(endpoint; this.allEndpoints) {
			ret ~= "\n\tasync " ~ endpoint.dName ~ "(";
			foreach(idx, param; endpoint.clientParameters) {
				if(idx)
					ret ~= ", ";
				ret ~= param.dName;
				if(includeTypes) {
					if(!param.required)
						ret ~= "?";
					ret ~= " : ";
					ret ~= param.tsName;
				}
			}
			ret ~= ")";
			if(includeTypes) {
				ret ~= " : Promise<";
				ret ~= endpoint.returns.tsName;
				ret ~= ">";
			}
			ret ~= " {\n";

			if(isSubresource)
				ret ~= "\t\treturn this._parent.doRequest(";
			else
				ret ~= "\t\treturn this.doRequest(";
			import std.conv;
			ret ~= "\"" ~ to!string(endpoint.requestMethod) ~ "\", ";
			if(isSubresource)
				ret ~= "\"" ~ baseUrl ~ this.urlPrefix ~ "/\" + this._id + \"/" ~ endpoint.urlName ~ "\", ";
			else
				ret ~= "\"" ~ baseUrl ~ this.urlPrefix ~ endpoint.urlName ~ "\", ";
			string headerParams = "{";
			string bodyParams = "{";
			foreach(idx, param; endpoint.clientParameters) {
				if(param.delivery == "header") {
					if(headerParams.length > 1)
						headerParams ~= ", ";
					headerParams ~= "\"" ~ param.name ~ "\": " ~ param.dName;
				} else {
					if(bodyParams.length > 1)
						bodyParams ~= ", ";
					bodyParams ~= "\"" ~ param.name ~ "\": " ~ param.dName;
				}
			}
			headerParams ~= "}";
			bodyParams ~= "}";

			ret ~= headerParams;
			ret ~= ", ";
			ret ~= bodyParams; // would be nice if this could take a FormData too

			ret ~= ")";
			if(includeTypes)
				ret ~= " as Promise<" ~ endpoint.returns.tsName ~ ">";
			ret ~= ";\n";

			ret ~= "\t}\n";
		}

		// each subresource has a constructor here that returns a helper object of the appropriate type
		foreach(subresource; this.subresources) {
			ret ~= "\n";
			ret ~= "\t" ~ subresource.urlPrefix ~ "(id";
			if(includeTypes)
				ret ~= " : string";
			ret ~= ")";
			if(includeTypes)
				ret ~= " : " ~ subresource.dName;
			ret ~= " {\n";
			// of this is a subresource, pass our parent. if we are not, pass ourselves. the "parent" is always the top-level entry point
			ret ~= "\t\treturn new " ~ subresource.dName ~ "(id, " ~ (isSubresource ? "this._parent" : "this") ~ ");\n";
			ret ~= "\t}\n";

		}
		/+
			writeln(endpoint.requestMethod, " ", starting, this.urlPrefix, endpoint.urlName, " (",endpoint.clientParameters,") => ", endpoint.returns);
		foreach(subresource; this.subresources)
			subresource.printInfo(starting ~ "/");
		+/

		ret ~= "\n}";

		foreach(subresource; this.subresources) {
			ret ~= "\n\n";
			ret ~= subresource.toBrowserScriptBinding(includeTypes, true, baseUrl ~ this.urlPrefix);
		}


		return ret;
	}

	abstract string dName() const;

}

private class ApiMetadataFor(T) : ApiMetadata {
	this(string urlPrefix, bool rejectFurther, bool isSubresource) {
		super(urlPrefix, rejectFurther, isSubresource);
	}

	override string dName() const {
		return __traits(identifier, T);
	}

	override immutable(ApiMethodMetadata[]) allEndpoints() const {
		return callableMethods();
	}

	version(D_OpenD)
	override string documentation() const {
		return __traits(docComment, T);
	}

	private __gshared ApiMetadata[] subresources_;
	override immutable(ApiMetadata[]) subresources() const {
		return cast(immutable) subresources_;
	}


	private __gshared ApiMethodMetadata[] callableMethods_; // populated at startup by standalone shared static ctors

	static immutable(ApiMethodMetadata[]) callableMethods() {
		return cast(immutable) callableMethods_;
	}
}

private DispatcherMetadata apiMetadataFactory(T)(string urlPrefix, bool rejectFurther, immutable(typeof(null)) dd) {
	return new ApiMetadataFor!T(urlPrefix, rejectFurther, false);
}


private string urlify(string name) pure {
	return beautify(name, '-', true, false);
}

private string beautify(string name, char space = ' ', bool allLowerCase = false, bool changeUnderscores = true) pure {
	if(name == "id")
		return allLowerCase ? name : "ID";

	char[160] buffer;
	int bufferIndex = 0;
	bool shouldCap = true;
	bool shouldSpace;
	bool lastWasCap;
	foreach(idx, char ch; name) {
		if(bufferIndex == buffer.length) return name; // out of space, just give up, not that important

		if((ch >= 'A' && ch <= 'Z') || ch == '_') {
			if(lastWasCap) {
				// two caps in a row, don't change. Prolly acronym.
			} else {
				if(idx)
					shouldSpace = true; // new word, add space
			}

			lastWasCap = true;
		} else {
			lastWasCap = false;
		}

		if(shouldSpace) {
			buffer[bufferIndex++] = space;
			if(bufferIndex == buffer.length) return name; // out of space, just give up, not that important
			shouldSpace = false;
		}
		if(changeUnderscores && ch == '_')
			continue;
		if(shouldCap) {
			if(ch >= 'a' && ch <= 'z')
				ch -= 32;
			shouldCap = false;
		}
		if(allLowerCase && ch >= 'A' && ch <= 'Z')
			ch += 32;
		buffer[bufferIndex++] = ch;
	}
	return buffer[0 .. bufferIndex].idup;
}

/*
string urlFor(alias func)() {
	return __traits(identifier, func);
}
*/

/++
	UDA: The name displayed to the user in auto-generated HTML.

	Default is `beautify(identifier)`.
+/
struct DisplayName {
	string name;
}

/++
	UDA: The name used in the URL or web parameter.

	Default is `urlify(identifier)` for functions and `identifier` for parameters and data members.
+/
struct UrlName {
	string name;
}

/++
	UDA: default format to respond for this method
+/
struct DefaultFormat { string value; }

class MissingArgumentException : Exception {
	string functionName;
	string argumentName;
	string argumentType;

	this(string functionName, string argumentName, string argumentType, string file = __FILE__, size_t line = __LINE__, Throwable next = null) {
		this.functionName = functionName;
		this.argumentName = argumentName;
		this.argumentType = argumentType;

		super("Missing Argument: " ~ this.argumentName, file, line, next);
	}
}



/++
	Base class that, when caught by the automatic wrappers, will create a specific http code and some headers.

	You should use a subclass that overrides [httpCode] and possibly [httpHeaders]. If this is inadequate, you
	can override [applyToCgi] instead for maximum flexibility. The default is just http 500: Internal Server Error.

	If you throw one of these after already outputting a response, you won't get the results you want. If you are going
	to throw one of these, make sure it is before you write any kind of response.

	History:
		Added July 8, 2026 (dub v13.0).
	See_Also:
		[ResourceNotFoundException]
+/
@CheckHttpCode
class HttpCodeException : Exception {
	/// Forwards to the base `Exception` constructor.
	this(string msg, string file = __FILE__, size_t line = __LINE__, Throwable next = null) {
		super(msg, file, line, next);
	}

	/++
		Called by automatic error presenter to show this error to a particular client.
	+/
	protected void applyToCgi(Cgi cgi) {
		if(cgi.outputtedResponseData)
			return;
		cgi.setResponseStatus(getHttpCodeText(httpCode));
	}
	/++
		Should return an integer constant indicating the http code this exception represents.
		Make sure it is one of the standard codes supported by [getHttpCodeText].
	+/
	int httpCode() { return 500; }
}

/++
	Throwing this will abort the request with a "403 Forbidden" error to the client.

	History:
		Added December 10, 2026.
+/
class ForbiddenException : HttpCodeException {
	this(string file = __FILE__, size_t line = __LINE__, Throwable next = null) {
		super("Forbidden", file, line, next);
	}

	override int httpCode() { return 403; }
}

/++
	You can throw this from an api handler to indicate a 404 response. This is done by the presentExceptionAsHtml function in the presenter.

	History:
		Added December 15, 2021 (dub v10.5). Changed to child of [HttpCodeException] on July 8, 2026 (dub v13.0).
+/
class ResourceNotFoundException : HttpCodeException {
	string resourceType;
	string resourceId;

	this(string resourceType, string resourceId, string file = __FILE__, size_t line = __LINE__, Throwable next = null) {
		this.resourceType = resourceType;
		this.resourceId = resourceId;

		super("Resource not found: " ~ resourceType ~ " " ~ resourceId, file, line, next);
	}

	override int httpCode() { return 404; }
}

/++
	History:
		Added October 9, 2026
+/
class UnsupportedContentTypeException : HttpCodeException {
	string got;
	string wanted;
	this(string got, string wanted, string file = __FILE__, size_t line = __LINE__, Throwable next = null) {
		this.got = got;
		this.wanted = wanted;

		super("Unsupported content type: " ~ got ~ ", we need " ~ wanted, file, line, next);
	}

	override int httpCode() { return 415; }

	override void applyToCgi(Cgi cgi) {
		super.applyToCgi(cgi);
		if(wanted.length)
			cgi.header("Accept-Post: " ~ wanted);
	}
}

private struct CheckHttpCode {
	template opChildOfUDAOn(alias symbol) {
		static if(is(typeof(symbol.__ctor) Params == __parameters))
			static assert(getHttpCodeText((new symbol(Params.init)).httpCode()));
	}
}

/++
	This can be attached to any constructor or function called from the cgi system.

	If it is present, the function argument can NOT be set from web params, but instead
	is set to the return value of the given `func`.

	If `func` can take a parameter of type [Cgi], it will be passed the one representing
	the current request. Otherwise, it must take zero arguments.

	Any params in your function of type `Cgi` are automatically assumed to take the cgi object
	for the connection. Any of type [Session] (with an argument) is	also assumed to come from
	the cgi object.

	const arguments are also supported.
+/
struct ifCalledFromWeb(alias func) {}

/++
	Some specific arguments are passed by something other than the normal argument

	History:
		Added October 9, 2026
+/
struct viaHeader {
	this(string headerName) {
		this.headerName = headerName.toLower;
	}
	string headerName;
}

/// ditto
enum viaBody;

private static bool setVariable(T)(string name, string paramName, T* what, string value) {
	import arsd.jsvar;
	import std.traits;

	static if(is(T == var)) {
		*what = var.fromJson(value);
		return true;
	} else static if(is(T == struct)) {
		if(name == paramName) {
			*what = T.init;
			return true;
		} else {
			// could be a child. gonna allow either obj.field OR obj[field]

			string afterName;

			if(name[paramName.length] == '[') {
				int count = 1;
				auto idx = paramName.length + 1;
				while(idx < name.length && count > 0) {
					if(name[idx] == '[')
						count++;
					else if(name[idx] == ']') {
						count--;
						if(count == 0) break;
					}
					idx++;
				}

				if(idx == name.length)
					return false; // malformed

				auto insideBrackets = name[paramName.length + 1 .. idx];
				afterName = name[idx + 1 .. $];

				name = name[0 .. paramName.length];

				paramName = insideBrackets;

			} else if(name[paramName.length] == '.') {
				paramName = name[paramName.length + 1 .. $];
				name = paramName;
				int p = 0;
				foreach(ch; paramName) {
					if(ch == '.' || ch == '[')
						break;
					p++;
				}

				afterName = paramName[p .. $];
				paramName = paramName[0 .. p];
			} else {
				return false;
			}

			if(paramName.length)
			// set the child member
			switch(paramName) {
				foreach(idx, memberName; __traits(allMembers, T))
				static if(__traits(compiles, __traits(getMember, T, memberName).offsetof)) {
					// data member!
					case memberName:
						return setVariable(name ~ afterName, paramName, &(__traits(getMember, *what, memberName)), value);
				}
				default:
					// ok, not a member
			}
		}

		return false;
	} else static if(is(T == enum)) {
		*what = to!T(value);
		return true;
	} else static if(isSomeString!T || isIntegral!T || isFloatingPoint!T) {
		*what = to!T(value);
		return true;
	} else static if(is(T == bool)) {
		*what = value == "1" || value == "yes" || value == "t" || value == "true" || value == "on";
		return true;
	} else static if(is(T == K[], K)) {
		K tmp;
		if(name == paramName) {
			// direct - set and append
			if(setVariable(name, paramName, &tmp, value)) {
				(*what) ~= tmp;
				return true;
			} else {
				return false;
			}
		} else {
			// child, append to last element
			// FIXME: what about range violations???
			auto ptr = &(*what)[(*what).length - 1];
			return setVariable(name, paramName, ptr, value);

		}
	} else static if(is(T == V[K], K, V)) {
		// assoc array, name[key] is valid
		if(name == paramName) {
			// no action necessary
			return true;
		} else if(name[paramName.length] == '[') {
			int count = 1;
			auto idx = paramName.length + 1;
			while(idx < name.length && count > 0) {
				if(name[idx] == '[')
					count++;
				else if(name[idx] == ']') {
					count--;
					if(count == 0) break;
				}
				idx++;
			}
			if(idx == name.length)
				return false; // malformed

			auto insideBrackets = name[paramName.length + 1 .. idx];
			auto afterName = name[idx + 1 .. $];

			auto k = to!K(insideBrackets);
			V v;
			if(auto ptr = k in *what)
				v = *ptr;

			name = name[0 .. paramName.length];
			//writeln(name, afterName, " ", paramName);

			auto ret = setVariable(name ~ afterName, paramName, &v, value);
			if(ret) {
				(*what)[k] = v;
				return true;
			}
		}

		return false;
	} else {
		static assert(0, "unsupported type for cgi call " ~ T.stringof);
	}

	//return false;
}


// it only looks at query params for GET requests, the rest must be in the body for a function argument.
template callFromCgi(alias method, T) {
	@(arsd.core.standalone) shared static this() @system {
		ApiMetadataFor!(__traits(parent, method)).callableMethods_ ~= new ApiMethodMetadataFor!method;
	}

auto callFromCgi(T dg, Cgi cgi) {

	// FIXME: any array of structs should also be settable or gettable from csv as well.

	// FIXME: think more about checkboxes and bools.

	import std.traits;
	import arsd.jsvar;

	Parameters!method params;
	alias idents = ParameterIdentifierTuple!method;
	alias defaults = ParameterDefaults!method;

	bool usesPostVariables = cgi.requestContentType == "application/x-www-form-urlencoded" || cgi.requestContentType.startsWith("multipart/form-data");
	bool usesJsonBody = cgi.requestContentType == "application/json";

	var jsonBody;
	if(usesJsonBody) {
		jsonBody = var.fromJson(cgi.postBody);
	}

	void setArgument(string name, string value) {
		int p;
		foreach(ch; name) {
			if(ch == '.' || ch == '[')
				break;
			p++;
		}

		auto paramName = name[0 .. p];

		sw: switch(paramName) {
			static if(is(typeof(method) P == __parameters))
			foreach(idx, param; P) {
				static if(mustNotBeSetFromWebParams!(P[idx], __traits(getAttributes, P[idx .. idx + 1]))) {
					// cannot be set from the outside
				} else {
					case idents[idx]:
						static if(is(param == Cgi.UploadedFile)) {
							params[idx] = cgi.files[name];
						} else static if(is(param : const Cgi.UploadedFile[])) {
							(cast() params[idx]) = cgi.filesArray[name];
						} else {
							setVariable(name, paramName, &params[idx], value);
						}
					break sw;
				}
			}
			default:
				// ignore; not relevant argument
		}
	}

	// first, check for missing arguments and initialize to defaults if necessary

	static if(is(typeof(method) P == __parameters))
	foreach(idx, param; P) {{
		// see: mustNotBeSetFromWebParams
		static if(is(param : Cgi)) {
			static assert(!is(param == immutable));
			cast() params[idx] = cgi;
		} else static if(is(param == Session!D, D)) {
			static assert(!is(param == immutable));
			cast() params[idx] = cgi.getSessionObject!D();
		} else {
			bool populated;
			foreach(uda; __traits(getAttributes, P[idx .. idx + 1])) {
				static if(is(uda == ifCalledFromWeb!func, alias func)) {
					static if(is(typeof(func(cgi))))
						params[idx] = func(cgi);
					else
						params[idx] = func();

					populated = true;
				} else static if(is(typeof(uda) == viaHeader)) {
					if(auto ptr = uda.headerName in cgi.requestHeaders) {
						params[idx] = to!(param)(*ptr);
					} else {
						static if(is(defaults[idx] == void)) {
							throw new MissingArgumentException(__traits(identifier, method), idents[idx], param.stringof);
						} else {
							params[idx] = defaults[idx];
						}
					}
					populated = true;
				} else static if(is(uda == viaBody)) {
					params[idx] == cgi.postBody;
					populated = true;

					if(usesPostVariables) {
						static if(is(param == string)) {
							params[idx] = cgi.postBody;
						} else static if(is(param == var)) {
							throw new UnsupportedContentTypeException(cgi.requestContentType, "application/json");
						} else static if(is(param == struct)) {
							void setArgumentStruct(string name, string value) {
								int p;
								foreach(ch; name) {
									if(ch == '.' || ch == '[')
										break;
									p++;
								}

								auto paramName = name[0 .. p];

								sw: switch(paramName) {
									foreach(idxName, memberName; __traits(allMembers, param)) {
										static if(is(typeof(&__traits(getMember, params[idx], memberName))))
										case memberName:
											setVariable(name, paramName, &__traits(getMember, params[idx], memberName), value);
										break sw;
									}
									default:
										// ignore; not relevant argument
								}
							}

							const(string)[] names = cgi.allGetNamesInOrder;
							const(string)[] values = cgi.allGetValuesInOrder;

							foreach(idx, name; names) {
								setArgumentStruct(name, values[idx]);
							}
						} else static assert(0, "unsupported type for viaBody " ~ param.stringof);
					} else if(usesJsonBody) {
						// FIXME: do we want to use a strict mode here?
						params[idx] = jsonBody.get!param;
					}
				}
			}

			if(!populated) {
				static if(__traits(compiles, { params[idx] = param.getAutomaticallyForCgi(cgi); } )) {
					params[idx] = param.getAutomaticallyForCgi(cgi);
					populated = true;
				}
			}

			if(!populated) {
				auto ident = idents[idx];
				if(cgi.requestMethod == Cgi.RequestMethod.GET) {
					if(ident !in cgi.get) {
						static if(is(defaults[idx] == void)) {
							static if(is(param == bool))
								params[idx] = false;
							else
								throw new MissingArgumentException(__traits(identifier, method), ident, param.stringof);
						} else
							params[idx] = defaults[idx];
					}
				} else if(usesPostVariables) {
					if(ident !in cgi.post) {
						static if(is(defaults[idx] == void)) {
							static if(is(param == bool))
								params[idx] = false;
							else
								throw new MissingArgumentException(__traits(identifier, method), ident, param.stringof);
						} else
							params[idx] = defaults[idx];
					}
				}
			}
		}
	}}

	// second, parse the arguments in order to build up arrays, etc.

	if(cgi.requestMethod == Cgi.RequestMethod.GET) {
		const(string)[] names = cgi.allGetNamesInOrder;
		const(string)[] values = cgi.allGetValuesInOrder;

		foreach(idx, name; names) {
			setArgument(name, values[idx]);
		}
	} else if(usesPostVariables) {
		const(string)[] names = cgi.allPostNamesInOrder;
		const(string)[] values = cgi.allPostValuesInOrder;

		foreach(idx, name; names) {
			setArgument(name, values[idx]);
		}
	} else if(usesJsonBody) {
		static if(is(typeof(method) P == __parameters))
		foreach(idx, param; P) {
			static if(!mustNotBeSetFromWebParams!(P[idx], __traits(getAttributes, P[idx .. idx + 1]))) {
				params[idx] = jsonBody[idents[idx]].get!param;
			}
		}
	}

	static if(is(ReturnType!method == void)) {
		typeof(null) ret;
		dg(params);
	} else {
		auto ret = dg(params);
	}

	// FIXME: format return values
	// options are: json, html, csv.
	// also may need to wrap in envelope format: none, html, or json.
	return ret;
}
}

private bool mustNotBeSetFromWebParams(T, attrs...)() {
	static if(is(T : const(Cgi))) {
		return true;
	} else static if(is(T : const(Session!D), D)) {
		return true;
	} else static if(__traits(compiles, T.getAutomaticallyForCgi(Cgi.init))) {
		return true;
	} else {
		foreach(uda; attrs)
			static if(is(uda == ifCalledFromWeb!func, alias func))
				return true;
			else static if(is(typeof(uda) == viaHeader))
				return true;
			else static if(is(uda == viaBody))
				return true;
		return false;
	}
}

private bool hasIfCalledFromWeb(attrs...)() {
	foreach(uda; attrs)
		static if(is(uda == ifCalledFromWeb!func, alias func))
			return true;
	return false;
}

/++
	Implies POST path for the thing itself, then GET will get the automatic form.

	The given customizer, if present, will be called as a filter on the Form object.

	History:
		Added December 27, 2020
+/
template AutomaticForm(alias customizer) { }

/++
	This is meant to be returned by a function that takes a form POST submission. You
	want to set the url of the new resource it created, which is set as the http
	Location header for a "201 Created" result, and you can also set a separate
	destination for browser users, which it sets via a "Refresh" header.

	The `resourceRepresentation` should generally be the thing you just created, and
	it will be the body of the http response when formatted through the presenter.
	The exact thing is up to you - it could just return an id, or the whole object, or
	perhaps a partial object.

	Examples:
	---
	class Test : WebObject {
		@(Cgi.RequestMethod.POST)
		CreatedResource!int makeThing(string value) {
			return CreatedResource!int(value.to!int, "/resources/id");
		}
	}
	---

	History:
		Added December 18, 2021
+/
struct CreatedResource(T) {
	static if(!is(T == void))
		T resourceRepresentation;
	string resourceUrl;
	string refreshUrl;
}

/+
/++
	This can be attached as a UDA to a handler to add a http Refresh header on a
	successful run. (It will not be attached if the function throws an exception.)
	This will refresh the browser the given number of seconds after the page loads,
	to the url returned by `urlFunc`, which can be either a static function or a
	member method of the current handler object.

	You might use this for a POST handler that is normally used from ajax, but you
	want it to degrade gracefully to a temporarily flashed message before reloading
	the main page.

	History:
		Added December 18, 2021
+/
struct Refresh(alias urlFunc) {
	int waitInSeconds;

	string url() {
		static if(__traits(isStaticFunction, urlFunc))
			return urlFunc();
		else static if(is(urlFunc : string))
			return urlFunc;
	}
}
+/

/+
/++
	Sets a filter to be run before

	A before function can do validations of params and log and stop the function from running.
+/
template Before(alias b) {}
template After(alias b) {}
+/

/+
	Argument conversions: for the most part, it is to!Thing(string).

	But arrays and structs are a bit different. Arrays come from the cgi array. Thus
	they are passed

	arr=foo&arr=bar <-- notice the same name.

	Structs are first declared with an empty thing, then have their members set individually,
	with dot notation. The members are not required, just the initial declaration.

	struct Foo {
		int a;
		string b;
	}
	void test(Foo foo){}

	foo&foo.a=5&foo.b=str <-- the first foo declares the arg, the others set the members

	Arrays of structs use this declaration.

	void test(Foo[] foo) {}

	foo&foo.a=5&foo.b=bar&foo&foo.a=9

	You can use a hidden input field in HTML forms to achieve this. The value of the naked name
	declaration is ignored.

	Mind that order matters! The declaration MUST come first in the string.

	Arrays of struct members follow this rule recursively.

	struct Foo {
		int[] a;
	}

	foo&foo.a=1&foo.a=2&foo&foo.a=1


	Associative arrays are formatted with brackets, after a declaration, like structs:

	foo&foo[key]=value&foo[other_key]=value


	Note: for maximum compatibility with outside code, keep your types simple. Some libraries
	do not support the strict ordering requirements to work with these struct protocols.

	FIXME: also perhaps accept application/json to better work with outside trash.


	Return values are also auto-formatted according to user-requested type:
		for json, it loops over and converts.
		for html, basic types are strings. Arrays are <ol>. Structs are <dl>. Arrays of structs are tables!
+/

/++
	A web presenter is responsible for rendering things to HTML to be usable
	in a web browser.

	They are passed as template arguments to the base classes of [WebObject]

	Responsible for displaying stuff as HTML. You can put this into your own aggregate
	and override it. Use forwarding and specialization to customize it.

	When you inherit from it, pass your own class as the CRTP argument. This lets the base
	class templates and your overridden templates work with each other.

	---
	class MyPresenter : WebPresenter!(MyPresenter) {
		@Override
		void presentSuccessfulReturnAsHtml(T : CustomType)(Cgi cgi, T ret, typeof(null) meta) {
			// present the CustomType
		}
		@Override
		void presentSuccessfulReturnAsHtml(T)(Cgi cgi, T ret, typeof(null) meta) {
			// handle everything else via the super class, which will call
			// back to your class when appropriate
			super.presentSuccessfulReturnAsHtml(cgi, ret);
		}
	}
	---

	The meta argument in there can be overridden by your own facility.

+/
class WebPresenter(CRTP) {

	/// A UDA version of the built-in `override`, to be used for static template polymorphism
	/// If you override a plain method, use `override`. If a template, use `@Override`.
	enum Override;

	/++
		Provides a hook to override the format for a response. Should be "json" or "html" usually.

		History:
			Added October 3, 2026
	+/
	string desiredFormat(Cgi cgi, string defaultFormat) {
		if(defaultFormat.length == 0) {
			// the accept header gives the requested formats in an order of prference
			if(auto ptr = "accept" in cgi.requestHeaders) {
				string accept = *ptr;
				auto htmlIdx = accept.indexOf("text/html");
				if(htmlIdx == -1)
					htmlIdx = accept.length;
				auto jsonIdx = accept.indexOf("application/json");
				if(jsonIdx == -1)
					jsonIdx = accept.length;
				if(htmlIdx < jsonIdx)
					defaultFormat = "html";
				else if(jsonIdx < htmlIdx || accept == "*/*")
					defaultFormat = "json";
			}

			// if not, we'll guess based on some assumptions
			if(defaultFormat.length == 0) {
				// json is easier to read on terminal
				if(cgi.isCalledWithCommandLineArguments)
					defaultFormat = "json";
				else if(cgi.userAgent.startsWith("curl/"))
					defaultFormat = "json";
				// and assume if we got sent json, they'd prefer json back
				else if(cgi.requestContentType == "application/json")
					defaultFormat = "json";
				// otherwise figure we in the browser
				else
					defaultFormat = "html";
			}
		}

		// then let the user override it on the command line
		return cgi.request("__format", defaultFormat);
	}

	private CustomElementExpander ceeCache;
	final CustomElementExpander getCustomElementExpander() {
		if(ceeCache is null) {
			ceeCache = customElementExpanderFactory();
			this.populateCustomElements(ceeCache);
		}
		return ceeCache;
	}

	/++
		HTML output can include custom elements to be expanded on the server. Learn more at [arsd.dom.CustomElementExpander].

		You should mostly override `populateCustomElements` rather than the factory, and call `super.populateCustomElements(cee)` to include the default custom elements, which cgi.d's default output may depend on.

		History:
			Added October 3, 2026
	+/
	CustomElementExpander customElementExpanderFactory() {
		return new CustomElementExpander();
	}

	/// ditto
	void populateCustomElements(CustomElementExpander cee) {

	cee.registerCustomElement(new RuntimeCustomElement(Html(`
	<Arsd-Custom-Element tagName="Arsd-Checkbox">
		<template>
			<div>
				<input type="checkbox" name="{name}" value="{value}" checked="{checked}" id="{thisId}" />
				<label for="{thisId}"><Arsd-Template-Children /></label>
			</div>
		</template>
		<style>
			& label {
				user-select: none;
			}
		</style>
	</Arsd-Custom-Element>
	`)));

	cee.registerCustomElement(new RuntimeCustomElement(Html(`
	<Arsd-Custom-Element tagName="Arsd-Radioset">
		<template>
			<Arsd-Template-Transform selector="option">
			<div>
				<input type="radio" name="{name}" value="{value}" id="{thisId}" checked="{selected}" />
				<label for="{thisId}"><Arsd-Template-Children /></label>
			</div>
			</Arsd-Template-Transform>
		</template>
		<style>
			& label {
				user-select: none;
			}
		</style>
	</Arsd-Custom-Element>
	`)));


	cee.registerCustomElement(new RuntimeCustomElement(Html(`
	<Arsd-Custom-Element tagName="Arsd-Checkbox-Multiselect">
		<template>
			<ul>
			<Arsd-Template-Transform selector="option">
				<li><Arsd-Checkbox name="{name}" value="{value}" checked="{selected}"><Arsd-Template-Children /></Arsd-Checkbox></li>
			</Arsd-Template-Transform>
			</ul>
		</template>
		<style>
			& > ul {
				margin: 0px;
				padding: 0px;
				list-style-type: none;
				& > li {
					padding-left: 0.25em;
					border-left: solid transparent 2px;
					&:has(:checked) {
						border-left-color: var(--selected-color, blue);
					}
				}
			}
		</style>
		<script>
		connectedCallback() {
			super.connectedCallback();

			var selectedCount = 0;
			var showingCount = 0;
			var totalCount = this.querySelectorAll("li").length;

			function updateStatusDisplay() {
				if(!this.statusDisplay)
					return;

				if(selectedCount === null)
					selectedCount = this.querySelectorAll(":checked").length;

				this.statusDisplay.textContent = selectedCount + " selected; " + showingCount + "/" + totalCount + " showing";
			}

			function doSearch(ele) {
				var finding = ele.value;
				var search = new RegExp(finding, "i");
				var list = ele.nextElementSibling.nextElementSibling;
				var all = list.querySelectorAll("li");

				selectedCount = 0;
				showingCount = 0;
				totalCount = all.length;
				for(var i = 0; i < all.length; i++) {
					var item = all[i];
					if(finding == "") {
						showingCount += 1;
						item.style.display = "";
					} else {
						if(item.textContent.match(search)) {
							item.style.display = "";
							showingCount += 1;
						} else {
							item.style.display = "none";
						}
					}

					if(item.querySelector(":checked"))
						selectedCount += 1;
				}

				updateStatusDisplay.call(this);

				// FIXME: update the status on checkbox change too
				// FIXME: make it so you can click the selected things to show just them
			}

			function refocusSearch(event) {
				var e = event.target;
				var div = e.closest("Arsd-Checkbox-Multiselect");
				if(!div)
					return;
				var search = div.querySelector("input[type=search]");
				if(search) {
					search.focus();
					search.setSelectionRange(0, -1);
				}
			}


			// 5 selected, 40/44 showing
			this.search = document.createElement("input");
			this.search.setAttribute("type", "search");
			this.search.setAttribute("placeholder", "search...");
			this.search.addEventListener("input", (event) => doSearch.call(this, event.target));
			this.insertBefore(this.search, this.firstChild);

			this.statusDisplay = document.createElement("div");
			this.search.after(this.statusDisplay);
			doSearch.call(this, this.search);

			this.addEventListener("click", (event) => refocusSearch(event));
			this.addEventListener("change", () => {
				selectedCount = null;
				updateStatusDisplay.call(this);
			});
		}
		disconnectedCallback() {
			// FIXME remove refocusSearch listener
			this.removeChild(this.search);
			this.removeChild(this.statusDisplay);
			this.search = null;
			this.statusDisplay = null;
		}
		</script>
	</Arsd-Custom-Element>
	`)));


	}

	void serveScriptJs(Cgi cgi) {
		serveChunkedSource(cgi, scriptWithMap(), "text/javascript");
	}
	void serveStyleCss(Cgi cgi) {
		serveChunkedSource(cgi, styleWithMap(), "text/css");
	}
	void serveChunkedSource(Cgi cgi, MappedSourceCode[] chunks, string contentType) {
		cgi.setResponseContentType(contentType);
		cgi.gzipResponse = true;

		string str;
		foreach(chunk; chunks) {
			str ~= chunk.content;
			str ~= "\n";
		}

		cgi.header("Sourcemap: " ~ cgi.pathInfo ~ ".map");

		cgi.write(str, true);
	}

	void serveScriptJsMap(Cgi cgi) {
		this.serveSourceMap(cgi, this.scriptWithMap());
	}
	void serveStyleCssMap(Cgi cgi) {
		this.serveSourceMap(cgi, this.styleWithMap());
	}
	void serveSourceMap(Cgi cgi, MappedSourceCode[] chunks) {
		import arsd.jsvar;

		string mappingsString;
		string[] sources;

		int previousSrcIndex = 0;
		int previousOutputLine = 0;
		foreach(srcIdx, chunk; chunks) {
			int outputLine = 0;
			sources ~= chunk.file;

			void outputLineMapping() {
				if(mappingsString.length)
					mappingsString ~= ";";

				// FIXME: if it came from a function the source line may not actually be right but meh

				mappingsString ~= base64VlqEncode(0); // column of line of generated code
				auto currentSourceIndex = srcIdx - previousSrcIndex;
				previousSrcIndex = cast(int) srcIdx;
				mappingsString ~= base64VlqEncode(cast(int) currentSourceIndex); // index of source file name, relative to last ouput
				auto currentLineNumber = (cast(int) chunk.line + outputLine);
				auto currentLineNumberRelative = currentLineNumber - previousOutputLine;
				previousOutputLine = currentLineNumber;
				mappingsString ~= base64VlqEncode(currentLineNumberRelative); // line in original source, relative to last output if not first, but since we initialize things to zero and subtracting zero is identity, this just works
				mappingsString ~= base64VlqEncode(0); // column of original source

				outputLine++;
			}

			foreach(ch; chunk.content) {
				if(ch == '\n')
					outputLineMapping();
			}

			outputLineMapping(); // I always put a \n at the end of a chunk too, beyond what is in the content
		}

		var map = var.emptyObject;
		map["version"] = 3;
		map.sources = sources;
		map.mappings = mappingsString;
		map.sourceRoot = "http://localhost:0"; // setting this so it doesn't try to download the files from the server
		// most everything is optional so ima try to not list too much

		cgi.setResponseContentType("application/json");
		cgi.gzipResponse = true;
		cgi.write(map.toJson(), true);
	}

	/++
		Provides browser script bindings for all items found in runtime reflection.

		History:
			Added October 22, 2026
	+/
	string javascriptBindings() {
		return DispatcherMetadata.javascriptBindings();
	}

	MappedSourceCode[] scriptWithMap() {
		// source maps use zero-based line numbers so the thing here has to -1 from dmd
		MappedSourceCode[] ret;

		ret ~= MappedSourceCode(
			CustomElementExpander.jsRewriteCode,
			__traits(getLocation, CustomElementExpander.jsRewriteCode)[0],
			__traits(getLocation, CustomElementExpander.jsRewriteCode)[1] - 1,
		);

		foreach(ce; getCustomElementExpander()) {
			ret ~= ce.scriptWrapped();
		}

		return ret;
	}

	MappedSourceCode[] styleWithMap() {
		MappedSourceCode[] ret = [
			MappedSourceCode(`
			:root {
				--mild-border: #ccc;
				--middle-border: #999;
				--accent-color: #f2f2f2;
				--sidebar-color: #fefefe;
			}
			`),
			MappedSourceCode(genericFormStyling()),
			MappedSourceCode(genericSiteStyling()),
		];

		foreach(ce; getCustomElementExpander()) {
			ret ~= ce.styleWrapped();
		}

		return ret;
	}

	deprecated("Override scriptWithMap instead and return minimally `super.scriptWithMap() ~ MappedSourceCode(your_script_string)`") string script() {
		return null;
	}

	deprecated("Override styleWithMap instead and return minimally `super.styleWithMap() ~ MappedSourceCode(your_style_string)`") string style() {
		return null;
	}

	string genericFormStyling() {
		return
q"css
			table.automatic-data-display {
				border-collapse: collapse;
				border: solid 1px var(--mild-border);
			}

			table.automatic-data-display td {
				vertical-align: top;
				border: solid 1px var(--mild-border);
				padding: 2px 4px;
			}

			table.automatic-data-display th {
				border: solid 1px var(--mild-border);
				border-bottom: solid 1px var(--middle-border);
				padding: 2px 4px;
			}

			ol.automatic-data-display {
				margin: 0px;
				/*
				list-style-position: inside;
				padding: 0px;
				*/
			}

			dl.automatic-data-display {

			}

			.automatic-form {
				max-width: 600px;
			}

			.form-field {
				margin: 0.5em;
				padding-left: 0.5em;
			}

			.label-text {
				display: block;
				font-weight: bold;
				margin-left: -0.5em;
			}

			.submit-button-holder {
				padding-left: 2em;
			}

			.add-array-button {

			}
css";
	}

	string genericSiteStyling() {
		return
q"css
			* { box-sizing: border-box; }
			html, body { margin: 0px; }
			body {
				font-family: sans-serif;
			}
			header {
				background: var(--accent-color);
				height: 64px;
			}
			footer {
				background: var(--accent-color);
				height: 64px;
			}
			#site-container {
				display: flex;
				flex-wrap: wrap;
			}
			main {
				flex: 1 1 auto;
				order: 2;
				min-height: calc(100vh - 64px - 64px);
				min-width: 80ch;
				padding: 4px;
				padding-left: 1em;
			}
			#sidebar {
				flex: 0 0 16em;
				order: 1;
				background: var(--sidebar-color);
			}
css";
	}

	deprecated("Add a `Cgi cgi` parameter now to your override.") Element htmlContainer() { assert(0); }

	import arsd.dom;
	Element htmlContainer(Cgi cgi) {
		auto document = new Document(q"html
<!DOCTYPE html>
<html class="no-script">
<head>
	<script>document.documentElement.classList.remove("no-script");</script>
	<style>.no-script requires-script { display: none; }</style>
	<title>D Application</title>
	<meta name="viewport" content="initial-scale=1, width=device-width" />
	<link rel="stylesheet" href="style.css" />
</head>
<body>
	<header></header>
	<div id="site-container">
		<main></main>
		<div id="sidebar"></div>
	</div>
	<footer></footer>
	<script src="script.js"></script>
</body>
</html>
html", true, true);

		return document.requireSelector("main");
	}

	/// Renders a response as an HTTP error with associated html body
	void renderBasicError(Cgi cgi, int httpErrorCode) {
		cgi.setResponseStatus(getHttpCodeText(httpErrorCode));
		auto c = htmlContainer(cgi);
		c.innerText = getHttpCodeText(httpErrorCode);
		cgi.setResponseContentType("text/html; charset=utf-8");
		cgi.write(c.parentDocument.toString(), true);
	}

	template methodMeta(alias method) {
		enum methodMeta = null;
	}

	void presentCsv(E)(Cgi cgi, E[] t) {
		string[][] csv;
		string[] header;
		csv.reserve(t.length + 1);
		foreach(memberName; __traits(allMembers, E))
			header ~= memberName;
		csv ~= header;
		foreach(item; t) {
			string[] row;

			import std.conv;
			foreach(memberName; __traits(allMembers, E))
				row ~= to!string(__traits(getMember, item, memberName));

			csv ~= row;
		}
		presentCsvHelper(cgi, csv);
	}

	private void presentCsvHelper(Cgi cgi, string[][] csv) {
		import arsd.csv;
		string fn = cgi.pathInfo;
		auto idx = fn.lastIndexOf("/");
		if(idx != -1)
			fn = fn[idx +1 .. $];
		fn ~= ".csv";
		cgi.setResponseContentType("text/csv");
		cgi.header("Content-Disposition: attachment; filename="~fn~";");
		cgi.write(toCsv(csv), true);
	}

	void presentSuccessfulReturn(T, Meta)(Cgi cgi, T ret, Meta meta, string format) {
		switch(format) {
			case "html":
				(cast(CRTP) this).presentSuccessfulReturnAsHtml(cgi, ret, meta);
			break;
			case "json":
				import arsd.jsvar;
				static if(is(typeof(ret) == MultipleResponses!Types, Types...)) {
					var json;
					foreach(index, type; Types) {
						if(ret.contains == index)
							json = ret.payload[index];
					}
				} else {
					var json = ret;
				}
				var envelope = json; // var.emptyObject;
				/*
				envelope.success = true;
				envelope.result = json;
				envelope.error = null;
				*/
				cgi.setResponseContentType("application/json");
				cgi.write(envelope.toJson(), true);
			break;
			case "csv":
				static if(is(T == E[], E)) {
					// FIXME: if it is an Element we can querySelector("table") and present that...
					static if(is(E == struct)) {
						presentCsv(cgi, ret);
						break;
					} else static if(is(E == string[])) {
						presentCsvHelper(cgi, ret);
						break;
					}
					goto default;
				} else {
					goto default;
				}
			default:
				cgi.setResponseStatus("406 Not Acceptable"); // not exactly but sort of.
		}
	}

	/// typeof(null) (which is also used to represent functions returning `void`) do nothing
	/// in the default presenter - allowing the function to have full low-level control over the
	/// response.
	void presentSuccessfulReturn(T : typeof(null), Meta)(Cgi cgi, T ret, Meta meta, string format) {
		// if they didn't output anything, we will set the no content response instead of cgi.d's default 200 OK
		if(cgi.responseStatus is null && !cgi.outputtedResponseData && !cgi.closed)
			cgi.setResponseStatus("204 No Content");
		// but otherwise, nothing intentionally!
	}

	/// Redirections are forwarded to [Cgi.setResponseLocation]
	void presentSuccessfulReturn(T : Redirection, Meta)(Cgi cgi, T ret, Meta meta, string format) {
		cgi.setResponseLocation(ret.to, true, getHttpCodeText(ret.code));
	}

	/// [CreatedResource]s send code 201 and will set the given urls, then present the given representation.
	void presentSuccessfulReturn(T : CreatedResource!R, Meta, R)(Cgi cgi, T ret, Meta meta, string format) {
		cgi.setResponseStatus(getHttpCodeText(201));
		if(ret.resourceUrl.length)
			cgi.header("Location: " ~ ret.resourceUrl);
		if(ret.refreshUrl.length)
			cgi.header("Refresh: 0;" ~ ret.refreshUrl);
		static if(!is(R == void))
			presentSuccessfulReturn(cgi, ret.resourceRepresentation, meta, format);
	}

	/// Multiple responses deconstruct the algebraic type and forward to the appropriate handler at runtime
	void presentSuccessfulReturn(T : MultipleResponses!Types, Meta, Types...)(Cgi cgi, T ret, Meta meta, string format) {
		bool outputted = false;
		foreach(index, type; Types) {
			if(ret.contains == index) {
				assert(!outputted);
				outputted = true;
				(cast(CRTP) this).presentSuccessfulReturn(cgi, ret.payload[index], meta, format);
			}
		}
		if(!outputted)
			assert(0);
	}

	/++
		An instance of the [arsd.dom.FileResource] interface has its own content type; assume it is a download of some sort if the filename member is non-null of the FileResource interface.
	+/
	void presentSuccessfulReturn(T : FileResource, Meta)(Cgi cgi, T ret, Meta meta, string format) {
		cgi.setCache(true); // not necessarily true but meh
		if(auto fn = ret.filename()) {
			cgi.header("Content-Disposition: attachment; filename="~fn~";");
		}
		cgi.setResponseContentType(ret.contentType);
		cgi.write(ret.getData(), true);
	}

	/// And the default handler for HTML will call [formatReturnValueAsHtml] and place it inside the [htmlContainer].
	void presentSuccessfulReturnAsHtml(T)(Cgi cgi, T ret, typeof(null) meta) {
		auto container = this.htmlContainer(cgi);
		container.appendChild(formatReturnValueAsHtml(ret));
		getCustomElementExpander().apply(container.parentDocument);
		cgi.write(container.parentDocument.toString(), true);
	}

	/++

		History:
			Added January 23, 2023 (dub v11.0)
	+/
	void presentExceptionalReturn(Meta)(Cgi cgi, Throwable t, Meta meta, string format) {
		switch(format) {
			case "html":
				(cast(CRTP) this).presentExceptionAsHtml(cgi, t, meta);
			break;
			case "json":
				(cast(CRTP) this).presentExceptionAsJson(cgi, t, meta);
			break;
			default:
		}
	}

	void presentExceptionAsJson(Meta)(Cgi cgi, Throwable t, Meta meta) {
		presentExceptionAsJsonImpl(cgi, t);
	}

	private void presentExceptionAsJsonImpl()(Cgi cgi, Throwable t) {
		if(auto e = cast(HttpCodeException) t) {
			e.applyToCgi(cgi);
		} else {
			cgi.setResponseStatus("500 Internal Server Error");

			cgi.setResponseContentType("application/json");
			import arsd.jsvar;
			var v = var.emptyObject;
			v.type = typeid(t).toString;
			v.msg = t.msg;
			debug
				v.fullString = t.toString();
			else
				v.fullString = t.msg;
			cgi.write(v.toJson(), true);
		}
	}


	/++
		If you override this, you will need to cast the exception type `t` dynamically,
		but can then use the template arguments here to refer back to the function.

		`func` is an alias to the method itself, and `dg` is a callable delegate to the same
		method on the live object. You could, in theory, change arguments and retry, but I
		provide that information mostly with the expectation that you will use them to make
		useful forms or richer error messages for the user.

		History:
			BREAKING CHANGE on January 23, 2023 (v11.0 ): it previously took an `alias func` and `T dg` to call the function again.
			I removed this in favor of a `Meta` param.

			Before: `void presentExceptionAsHtml(alias func, T)(Cgi cgi, Throwable t, T dg)`

			After: `void presentExceptionAsHtml(Meta)(Cgi cgi, Throwable t, Meta meta)`

			If you used the func for something, move that something into your `methodMeta` template.

			What is the benefit of this change? Somewhat smaller executables and faster builds thanks to more reused functions, together with
			enabling an easier implementation of [presentExceptionalReturn].
	+/
	void presentExceptionAsHtml(Meta)(Cgi cgi, Throwable t, Meta meta) {
		Form af;
		/+
		foreach(attr; __traits(getAttributes, func)) {
			static if(__traits(isSame, attr, AutomaticForm)) {
				af = createAutomaticFormForFunction!(func)(dg);
			}
		}
		+/
		presentExceptionAsHtmlImpl(cgi, t, af);
	}

	void presentExceptionAsHtmlImpl(Cgi cgi, Throwable t, Form automaticForm) {
		if(auto e = cast(HttpCodeException) t) {
			auto container = this.htmlContainer(cgi);

			container.addChild("p", e.msg);

			e.applyToCgi(cgi);
			getCustomElementExpander().apply(container.parentDocument);

			cgi.write(container.parentDocument.toString(), true);
		} else if(auto mae = cast(MissingArgumentException) t) {
			if(automaticForm is null)
				goto generic;
			auto container = this.htmlContainer(cgi);
			if(cgi.requestMethod == Cgi.RequestMethod.POST)
				container.appendChild(Element.make("p", "Argument `" ~ mae.argumentName ~ "` of type `" ~ mae.argumentType ~ "` is missing"));
			container.appendChild(automaticForm);
			getCustomElementExpander().apply(container.parentDocument);

			cgi.write(container.parentDocument.toString(), true);
		} else {
			generic:
			auto container = this.htmlContainer(cgi);

			// import std.stdio; writeln(t.toString());

			container.appendChild(exceptionToElement(t));

			container.addChild("h4", "GET");
			foreach(k, v; cgi.get) {
				auto deets = container.addChild("details");
				deets.addChild("summary", k);
				deets.addChild("div", v);
			}

			container.addChild("h4", "POST");
			foreach(k, v; cgi.post) {
				auto deets = container.addChild("details");
				deets.addChild("summary", k);
				deets.addChild("div", v);
			}


			if(!cgi.outputtedResponseData)
				cgi.setResponseStatus("500 Internal Server Error");
			getCustomElementExpander().apply(container.parentDocument);
			cgi.write(container.parentDocument.toString(), true);
		}
	}

	Element exceptionToElement(Throwable t) {
		auto div = Element.make("div");
		div.addClass("exception-display");

		div.addChild("p", t.msg);
		div.addChild("p", "Inner code origin: " ~ typeid(t).name ~ "@" ~ t.file ~ ":" ~ to!string(t.line));

		auto pre = div.addChild("pre");
		string s;
		s = t.toString();
		Element currentBox;
		bool on = false;
		foreach(line; s.splitLines) {
			if(!on && line.startsWith("-----"))
				on = true;
			if(!on) continue;
			if(line.indexOf("arsd/") != -1) {
				if(currentBox is null) {
					currentBox = pre.addChild("details");
					currentBox.addChild("summary", "Framework code");
				}
				currentBox.addChild("span", line ~ "\n");
			} else {
				pre.addChild("span", line ~ "\n");
				currentBox = null;
			}
		}

		return div;
	}

	/++
		Returns an element for a particular type
	+/
	Element elementFor(T)(string displayName, string name, Element function() udaSuggestion) {
		import std.traits;
		import arsd.jsvar;

		auto div = Element.make("div");
		div.addClass("form-field");

		static if(is(T : const Cgi.UploadedFile)) {
			Element lbl;
			if(displayName !is null) {
				lbl = div.addChild("label");
				lbl.addChild("span", displayName, "label-text");
				lbl.appendText(" ");
			} else {
				lbl = div;
			}
			auto i = lbl.addChild("input", name);
			i.attrs.name = name;
			i.attrs.type = "file";
			i.attrs.multiple = "multiple";
		} else static if(is(T == Cgi.UploadedFile)) {
			Element lbl;
			if(displayName !is null) {
				lbl = div.addChild("label");
				lbl.addChild("span", displayName, "label-text");
				lbl.appendText(" ");
			} else {
				lbl = div;
			}
			auto i = lbl.addChild("input", name);
			i.attrs.name = name;
			i.attrs.type = "file";
		} else static if(is(T == enum)) {
			Element lbl;
			if(displayName !is null) {
				lbl = div.addChild("label");
				lbl.addChild("span", displayName, "label-text");
				lbl.appendText(" ");
			} else {
				lbl = div;
			}
			auto i = lbl.addChild("select", name);
			i.attrs.name = name;

			foreach(memberName; __traits(allMembers, T))
				i.addChild("option", memberName);

		} else static if(is(T == var)) {
			Element lbl;
			if(displayName !is null) {
				lbl = div.addChild("label");
				lbl.addChild("span", displayName, "label-text");
				lbl.appendText(" ");
			} else {
				lbl = div;
			}
			auto i = lbl.addChild("input", name);
			i.attrs.name = name;
			i.attrs.placeholder = "json string...";
			i.attrs.type = "text";
		} else static if(is(T == struct)) {
			if(displayName !is null)
				div.addChild("span", displayName, "label-text");
			auto fieldset = div.addChild("fieldset");
			fieldset.addChild("legend", beautify(T.stringof)); // FIXME
			fieldset.addChild("input", name);
			foreach(idx, memberName; __traits(allMembers, T))
			static if(__traits(compiles, __traits(getMember, T, memberName).offsetof)) {
				fieldset.appendChild(elementFor!(typeof(__traits(getMember, T, memberName)))(beautify(memberName), name ~ "." ~ memberName, null /* FIXME: pull off the UDA */));
			}
		} else static if(isSomeString!T || isIntegral!T || isFloatingPoint!T) {
			Element lbl;
			if(displayName !is null) {
				lbl = div.addChild("label");
				lbl.addChild("span", displayName, "label-text");
				lbl.appendText(" ");
			} else {
				lbl = div;
			}
			Element i;
			if(udaSuggestion) {
				i = udaSuggestion();
				lbl.appendChild(i);
			} else {
				i = lbl.addChild("input", name);
			}
			i.attrs.name = name;
			static if(isSomeString!T)
				i.attrs.type = "text";
			else
				i.attrs.type = "number";
			if(i.tagName == "textarea")
				i.textContent = to!string(T.init);
			else
				i.attrs.value = to!string(T.init);
		} else static if(is(T == bool)) {
			Element lbl;
			if(displayName !is null) {
				lbl = div.addChild("label");
				lbl.addChild("span", displayName, "label-text");
				lbl.appendText(" ");
			} else {
				lbl = div;
			}
			auto i = lbl.addChild("input", name);
			i.attrs.type = "checkbox";
			i.attrs.value = "true";
			i.attrs.name = name;
		} else static if(is(T == K[], K)) {
			auto templ = div.addChild("template");
			templ.appendChild(elementFor!(K)(null, name, null /* uda??*/));
			if(displayName !is null)
				div.addChild("span", displayName, "label-text");
			auto btn = div.addChild("button");
			btn.addClass("add-array-button");
			btn.attrs.type = "button";
			btn.innerText = "Add";
			btn.attrs.onclick = q{
				var a = document.importNode(this.parentNode.firstChild.content, true);
				this.parentNode.insertBefore(a, this);
			};
		} else static if(is(T == V[K], K, V)) {
			div.innerText = "assoc array not implemented for automatic form at this time";
		} else {
			static assert(0, "unsupported type for cgi call " ~ T.stringof);
		}


		return div;
	}

	/// creates a form for gathering the function's arguments
	Form createAutomaticFormForFunction(alias method, T)(T dg) {
		auto form = cast(Form) Element.make("form");

		form.method = "POST"; // FIXME

		form.addClass("automatic-form");

		string formDisplayName = beautify(__traits(identifier, method));
		foreach(attr; __traits(getAttributes, method))
			static if(is(typeof(attr) == DisplayName))
				formDisplayName = attr.name;
		form.addChild("h3", formDisplayName);

		import std.traits;

		//Parameters!method params;
		//alias idents = ParameterIdentifierTuple!method;
		//alias defaults = ParameterDefaults!method;

		static if(is(typeof(method) P == __parameters))
		foreach(idx, _; P) {{

			alias param = P[idx .. idx + 1];

			static if(!mustNotBeSetFromWebParams!(param[0], __traits(getAttributes, param))) {
				string displayName = beautify(__traits(identifier, param));
				Element function() element;
				foreach(attr; __traits(getAttributes, param)) {
					static if(is(typeof(attr) == DisplayName))
						displayName = attr.name;
					else static if(is(typeof(attr) : typeof(element))) {
						element = attr;
					}
				}
				auto i = form.appendChild(elementFor!(param)(displayName, __traits(identifier, param), element));
				if(i.querySelector("input[type=file]") !is null)
					form.setAttribute("enctype", "multipart/form-data");
			}
		}}

		form.addChild("div", Html(`<input type="submit" value="Submit" />`), "submit-button-holder");

		return form;
	}

	/// creates a form for gathering object members (for the REST object thing right now)
	Form createAutomaticFormForObject(T)(T obj) {
		auto form = cast(Form) Element.make("form");

		form.addClass("automatic-form");

		form.addChild("h3", beautify(__traits(identifier, T)));

		import std.traits;

		//Parameters!method params;
		//alias idents = ParameterIdentifierTuple!method;
		//alias defaults = ParameterDefaults!method;

		foreach(idx, memberName; __traits(derivedMembers, T)) {{
		static if(__traits(compiles, __traits(getMember, obj, memberName).offsetof)) {
			string displayName = beautify(memberName);
			Element function() element;
			foreach(attr; __traits(getAttributes,  __traits(getMember, T, memberName)))
				static if(is(typeof(attr) == DisplayName))
					displayName = attr.name;
				else static if(is(typeof(attr) : typeof(element)))
					element = attr;
			form.appendChild(elementFor!(typeof(__traits(getMember, T, memberName)))(displayName, memberName, element));

			form.setValue(memberName, to!string(__traits(getMember, obj, memberName)));
		}}}

		form.addChild("div", Html(`<input type="submit" value="Submit" />`), "submit-button-holder");

		return form;
	}

	///
	Element formatReturnValueAsHtml(T)(T t) {
		import std.traits;
		import arsd.jsvar;

		static if(is(T == typeof(null))) {
			return Element.make("span");
		} else static if(is(T : Element)) {
			return t;
		} else static if(is(T == MultipleResponses!Types, Types...)) {
			foreach(index, type; Types) {
				if(t.contains == index)
					return formatReturnValueAsHtml(t.payload[index]);
			}
			assert(0);
		} else static if(is(T == Paginated!E, E)) {
			auto e = Element.make("div").addClass("paginated-result");
			e.appendChild(formatReturnValueAsHtml(t.items));
			if(t.nextPageUrl.length)
				e.appendChild(Element.make("a", "Next Page", t.nextPageUrl));
			return e;
		} else static if(is(T == var)) {
			return Element.make("pre", t.toJson());
		} else static if(isIntegral!T || isSomeString!T || isFloatingPoint!T) {
			return Element.make("span", to!string(t), "automatic-data-display");
		} else static if(is(T == V[K], K, V)) {
			auto dl = Element.make("dl");
			dl.addClass("automatic-data-display associative-array");
			foreach(k, v; t) {
				dl.addChild("dt", to!string(k));
				dl.addChild("dd", formatReturnValueAsHtml(v));
			}
			return dl;
		} else static if(is(T == struct)) {
			auto dl = Element.make("dl");
			dl.addClass("automatic-data-display struct");

			foreach(idx, memberName; __traits(allMembers, T))
			static if(__traits(compiles, __traits(getMember, T, memberName).offsetof)) {
				dl.addChild("dt", beautify(memberName));
				dl.addChild("dd", formatReturnValueAsHtml(__traits(getMember, t, memberName)));
			}

			return dl;
		} else static if(is(T == bool)) {
			return Element.make("span", t ? "true" : "false", "automatic-data-display");
		} else static if(is(T == E[], E) || is(T == E[N], E, size_t N)) {
			static if(is(E : RestObject!Proxy, Proxy)) {
				// treat RestObject similar to struct
				auto table = cast(Table) Element.make("table");
				table.addClass("automatic-data-display");
				string[] names;
				foreach(idx, memberName; __traits(derivedMembers, E))
				static if(__traits(compiles, __traits(getMember, E, memberName).offsetof)) {
					names ~= beautify(memberName);
				}
				table.appendHeaderRow(names);

				foreach(l; t) {
					auto tr = table.appendRow();
					foreach(idx, memberName; __traits(derivedMembers, E))
					static if(__traits(compiles, __traits(getMember, E, memberName).offsetof)) {
						static if(memberName == "id") {
							string val = to!string(__traits(getMember, l, memberName));
							tr.addChild("td", Element.make("a", val, E.stringof.toLower ~ "s/" ~ val)); // FIXME
						} else {
							tr.addChild("td", formatReturnValueAsHtml(__traits(getMember, l, memberName)));
						}
					}
				}

				return table;
			} else static if(is(E == struct)) {
				// an array of structs is kinda special in that I like
				// having those formatted as tables.
				auto table = cast(Table) Element.make("table");
				table.addClass("automatic-data-display");
				string[] names;
				foreach(idx, memberName; __traits(allMembers, E))
				static if(__traits(compiles, __traits(getMember, E, memberName).offsetof)) {
					names ~= beautify(memberName);
				}
				table.appendHeaderRow(names);

				foreach(l; t) {
					auto tr = table.appendRow();
					foreach(idx, memberName; __traits(allMembers, E))
					static if(__traits(compiles, __traits(getMember, E, memberName).offsetof)) {
						tr.addChild("td", formatReturnValueAsHtml(__traits(getMember, l, memberName)));
					}
				}

				return table;
			} else {
				// otherwise, I will just make a list.
				auto ol = Element.make("ol");
				ol.addClass("automatic-data-display");
				foreach(e; t)
					ol.addChild("li", formatReturnValueAsHtml(e));
				return ol;
			}
		} else static if(is(T : Object)) {
			static if(is(typeof(t.toHtml()))) // FIXME: maybe i will make this an interface
				return Element.make("div", t.toHtml());
			else
				return Element.make("div", t.toString());
		} else static assert(0, "bad return value for cgi call " ~ T.stringof);

		assert(0);
	}

}

/++
	The base class for the [dispatcher] function and object support.
+/
class WebObject {
	//protected Cgi cgi;

	deprecated("Move anything you used to do in here to a constructor instead. This method is no longer called and will be removed in a future version.") protected void initialize(Cgi cgi) {
		//this.cgi = cgi;
	}
}

/++
	Can return one of the given types, decided at runtime. The syntax
	is to declare all the possible types in the return value, then you
	can `return typeof(return)(...value...)` to construct it.

	It has an auto-generated constructor for each value it can hold.

	---
	MultipleResponses!(Redirection, string) getData(int how) {
		if(how & 1)
			return typeof(return)(Redirection("http://dpldocs.info/"));
		else
			return typeof(return)("hi there!");
	}
	---

	If you have lots of returns, you could, inside the function, `alias r = typeof(return);` to shorten it a little.
+/
struct MultipleResponses(T...) {
	private size_t contains;
	private union {
		private T payload;
	}

	static foreach(index, type; T)
	public this(type t) {
		contains = index;
		payload[index] = t;
	}

	/++
		This is primarily for testing. It is your way of getting to the response.

		Let's say you wanted to test that one holding a Redirection and a string actually
		holds a string, by name of "test":

		---
			auto valueToTest = your_test_function();

			valueToTest.visit(
				(Redirection r) { assert(0); }, // got a redirection instead of a string, fail the test
				(string s) { assert(s == "test"); } // right value, go ahead and test it.
			);
		---

		History:
			Was horribly broken until June 16, 2022. Ironically, I wrote it for tests but never actually tested it.
			It tried to use alias lambdas before, but runtime delegates work much better so I changed it.
	+/
	void visit(Handlers...)(Handlers handlers) {
		template findHandler(type, int count, HandlersToCheck...) {
			static if(HandlersToCheck.length == 0)
				enum findHandler = -1;
			else {
				static if(is(typeof(HandlersToCheck[0].init(type.init))))
					enum findHandler = count;
				else
					enum findHandler = findHandler!(type, count + 1, HandlersToCheck[1 .. $]);
			}
		}
		foreach(index, type; T) {
			enum handlerIndex = findHandler!(type, 0, Handlers);
			static if(handlerIndex == -1)
				static assert(0, "Type " ~ type.stringof ~ " was not handled by visitor");
			else {
				if(index == this.contains)
					handlers[handlerIndex](this.payload[index]);
			}
		}
	}

	/+
	auto toArsdJsvar()() {
		import arsd.jsvar;
		return var(null);
	}
	+/
}

// FIXME: implement this somewhere maybe
struct RawResponse {
	int code;
	string[] headers;
	const(ubyte)[] responseBody;
}

/++
	You can return this from [WebObject] subclasses for redirections.

	(though note the static types means that class must ALWAYS redirect if
	you return this directly. You might want to return [MultipleResponses] if it
	can be conditional)
+/
struct Redirection {
	string to; /// The URL to redirect to.
	int code = 303; /// The HTTP code to return.
}

/++
	Serves a class' methods, as a kind of low-state RPC over the web. To be used with [dispatcher].

	Usage of this function will add a dependency on [arsd.dom] and [arsd.jsvar] unless you have overriden
	the presenter in the dispatcher.

	FIXME: explain this better

	You can overload functions to a limited extent: you can provide a zero-arg and non-zero-arg function,
	and non-zero-arg functions can filter via UDAs for various http methods. Do not attempt other overloads,
	the runtime result of that is undefined.

	A method is assumed to allow any http method unless it lists some in UDAs, in which case it is limited to only those.
	(this might change, like maybe i will use pure as an indicator GET is ok. idk.)

	$(WARNING
		---
		// legal in D, undefined runtime behavior with cgi.d, it may call either method
		// even if you put different URL udas on it, the current code ignores them.
		void foo(int a) {}
		void foo(string a) {}
		---
	)

	See_Also: [serveRestObject], [serveStaticFile]
+/
auto serveApi(T)(string urlPrefix) {
	assert(urlPrefix[$ - 1] == '/');
	return serveApiInternal!T(urlPrefix);
}

private string nextPieceFromSlash(ref string remainingUrl) {
	if(remainingUrl.length == 0) {
		auto ident = remainingUrl;
		remainingUrl = null;
		return ident;
	}
	int slash = 0;
	while(slash < remainingUrl.length && remainingUrl[slash] != '/')
		slash++;

	// I am specifically passing `null` to differentiate it vs empty string
	// so in your ctor, `items` means new T(null) and `items/` means new T("")
	auto ident = remainingUrl.length == 0 ? null : remainingUrl[0 .. slash];

	// again notice "" vs null here!
	if(slash == remainingUrl.length)
		remainingUrl = null;
	else
		remainingUrl = remainingUrl[slash + 1 .. $];

	return ident;
}

unittest {
	string url = "/foo/bar";
	assert(nextPieceFromSlash(url) == "");
	assert(nextPieceFromSlash(url) == "foo");
	assert(nextPieceFromSlash(url) == "bar");
	assert(nextPieceFromSlash(url) is null);
	assert(nextPieceFromSlash(url) is null);
	assert(url is null);

	// same as the above, but instead of foo and bar we get empty strings there too
	url = "//";
	assert(nextPieceFromSlash(url) == "");
	assert(nextPieceFromSlash(url) == "");
	assert(nextPieceFromSlash(url) == "");
	assert(nextPieceFromSlash(url) is null);
	assert(nextPieceFromSlash(url) is null);
}

/++
	UDA used to indicate to the [dispatcher] that a trailing slash should always be added to or removed from the url. It will do it as a redirect header as-needed.
+/
enum AddTrailingSlash;
/// ditto
enum RemoveTrailingSlash;

private bool needsSubresourceId(T)() {
	static if(is(typeof(T.__ctor) P == __parameters)) {
		foreach(pidx, param; P) {
			static if(is(param == string)) {
				bool special;
				foreach(attr; __traits(getAttributes, P[pidx .. pidx + 1])) {
					special = true;
				}
				if(!special)
					return true;
			}
		}
	}

	return false;
}

// also see mustNotBeSetFromWebParams
private template populateFactoryOrConstructorArgs(alias ctor, Presenter, P2...) {
	static if(is(typeof(ctor) P == __parameters))
	void populateFactoryOrConstructorArgs(Cgi cgi, Presenter presenter, scope string delegate() subresourceId, ref typeof(P2) params) {
		foreach(pidx, param; P) {
			static if(is(param : Cgi)) {
				static assert(!is(param == immutable));
				cast() params[pidx] = cgi;
			} else static if(is(param == typeof(presenter))) {
				cast() param[pidx] = presenter;
			} else static if(is(param == Session!D, D)) {
				static assert(!is(param == immutable));
				cast() params[pidx] = cgi.getSessionObject!D();
			} else {
				static if(hasIfCalledFromWeb!(__traits(getAttributes, P[pidx .. pidx + 1]))) {
					foreach(uda; __traits(getAttributes, P[pidx .. pidx + 1])) {
						static if(is(uda == ifCalledFromWeb!func, alias func)) {
							static if(is(typeof(func(cgi))))
								params[pidx] = func(cgi);
							else
								params[pidx] = func();
						}
					}
				} else {
					static if(__traits(compiles, { params[pidx] = param.getAutomaticallyForCgi(cgi); } )) {
						params[pidx] = param.getAutomaticallyForCgi(cgi);
					} else static if(is(param == string)) {
						bool special = false;
						string headerName = null;
						foreach(attr; __traits(getAttributes, P[pidx .. pidx + 1])) {
							static if(is(typeof(attr) == viaHeader)) {
								special = true;
								headerName = attr.headerName;
							}
						}
						if(special) {
							if(headerName in cgi.requestHeaders)
								params[pidx] = cgi.requestHeaders[headerName];
							else
								{} // FIXME: default?
						} else {
							auto ident = subresourceId();
							if(ident is null) {
								/+
								// trailing slash mandated on subresources
								cgi.setResponseLocation(cgi.pathInfo ~ "/");
								return true;
								+/
							}
							params[pidx] = ident;
						}
					} else static assert(0, "illegal type for subresource " ~ param.stringof);
				}
			}
		}
	}
}

unittest {
	alias Presenter = typeof(null);
	static int func() {
		return 55;
	}
	static class A : WebObject {
		// various types are generally restricted from constructor/factory functions
		// unless they are marked with the ifCalledFromWeb function to inject them
		this(@ifCalledFromWeb!func int a) {
			assert(a == 55);
		}
	}
	A a = apiObjectFactory!(A, Presenter)(null, null, null, null);
	assert(a !is null);
}

private T apiObjectFactory(T, Presenter)(Cgi cgi, Presenter presenter, string remainingUrl, string subresourceId) {
	static if(is(typeof(T.__ctor) P == __parameters)) {
		P params;
		populateFactoryOrConstructorArgs!(T.__ctor, Presenter, P)(cgi, presenter, () { return subresourceId; }, params);

		return new T(params);
	} else {
		return new T();
	}
}

private auto serveApiInternal(T)(string urlPrefix) {

	import arsd.dom;
	import arsd.jsvar;

	static bool internalHandler(Presenter)(string urlPrefix, Cgi cgi, Presenter presenter, immutable void* details) {
		string remainingUrl = cgi.pathInfo[urlPrefix.length .. $];


		static immutable Cgi.RequestMethod[] toAttemptForOptions = [
			Cgi.RequestMethod.OPTIONS,
			Cgi.RequestMethod.GET,
			Cgi.RequestMethod.POST,
			Cgi.RequestMethod.DELETE,
			Cgi.RequestMethod.PATCH,
			Cgi.RequestMethod.PUT,
			// QUERY and HEAD are integrated with GET here and the others should not even be offered
		];

		//bool[toAttemptForOptions.length] optionsHits = false;
		int optionsAttemptPosition = 0;

		Cgi.RequestMethod effectiveRequestMethod;
		if(cgi.requestMethod == Cgi.RequestMethod.QUERY || cgi.requestMethod == Cgi.RequestMethod.HEAD)
			effectiveRequestMethod = Cgi.RequestMethod.GET;
		else
			effectiveRequestMethod = cgi.requestMethod;

		options_loop:
		if(cgi.requestMethod == Cgi.RequestMethod.OPTIONS) {
			effectiveRequestMethod = toAttemptForOptions[optionsAttemptPosition];
		}

		// gotta extract the resource id first, if there is going to be one, or else the method match later won't work
		// since the lazy factory would otherwise mutate remainingUrl late (nextPieceFromSlash takes it as ref)
		string subresourceId = needsSubresourceId!T ? nextPieceFromSlash(remainingUrl) : null;

		bool hit;

		try {
			hit = internalHandlerWithObject!T(effectiveRequestMethod, arsd.core.toDelegate(&apiObjectFactory!(T, Presenter)), subresourceId, remainingUrl, cgi, presenter);
		} catch(Throwable t) {
			if(cgi.closed)
				throw t;
			static if(is(typeof(T.__ctor))) {
				presenter.presentExceptionalReturn(cgi, t, presenter.methodMeta!(__traits(getMember, T, "__ctor")), presenter.desiredFormat(cgi, null));
			} else {
				presenter.presentExceptionalReturn(cgi, t, null, presenter.desiredFormat(cgi, null));
			}
			return true;
		}

		if(cgi.requestMethod == Cgi.RequestMethod.OPTIONS) {
			// this whole thing is about trying to automatically determine what the options are
			// but i don't think that is really necessary, and actually running the constructors provides
			// value in stuff like doing auth checks too, which gets awkward if it tries to test all the possibilities;
			// the ctors may be run multiple times. so im going with basically just leaving OPTIONS as calling constructors
			// but nothing else UNLESS there is an *explicit* OPTIONS handler on that path. It will not 404 however if ANYTHING
			// matches on the path.

			// optionsHits[optionsAttemptPosition] = hit;
			optionsAttemptPosition++;
			if(optionsAttemptPosition == toAttemptForOptions.length) {
				// haven't found a hit yet, so there must not be one, do normal 404 processing (or try the next object)
				return false;
			} else {
				// we will return on the first hit...
				if(hit) {
					// https://developer.mozilla.org/en-US/docs/Web/HTTP/Guides/CORS
					// peek behind the curtain to see if they set something already
					if(cgi.responseStatus is null) {
						cgi.setResponseStatus("204 No Content");
						cgi.write("", true);
					}

					return true;
				} else {
					goto options_loop;
				}
			}
		}

		return hit;
	}

	static bool apiObjectMethodCaller(T, string methodName, size_t overloadIdx, Presenter, ParentObjectFactory)(Cgi.RequestMethod effectiveRequestMethod, string remainingUrl, string subresourceId, Cgi cgi, ParentObjectFactory objFactory, Presenter presenter) {
		alias overload = __traits(getOverloads, T, methodName)[overloadIdx];

		static if(is(typeof(overload) P == __parameters))
		static if(is(typeof(overload) R == return)) {
			static if(is(R : WebObject)) {
				// if it returns a WebObject, it is considered a subresource. That means the url is dispatched like the ctor above in the apiObjectFactory.

				// the only argument it is allowed to take, outside of cgi, session, and set up thingies, is a single string

				// subresource_ctor

				EnsureSubresourceRegistration!(T, urlify(methodName), R)();

				P params;

				populateFactoryOrConstructorArgs!(overload, Presenter, P)(cgi, presenter, () { return nextPieceFromSlash(remainingUrl); }, params);

				R factory(Cgi cgi, Presenter presenter, string remainingUrl, string subresourceId) {
					T obj = objFactory(cgi, presenter, remainingUrl, subresourceId);
					if(obj is null || cgi.closed)
						return null;
					// yes, i need to spell out R and P here or else it will just give me the address of the first overload, not the specific overload im requesting
					scope R delegate(P) overloadDg = &(__traits(getOverloads, obj, methodName)[overloadIdx]);
					return overloadDg(params);
				}
				return internalHandlerWithObject!(R, Presenter)(effectiveRequestMethod, &factory, subresourceId, remainingUrl, cgi, presenter);
			} else {
				// 404 it if any url left - not a subresource means we don't get to play with that!
				if(remainingUrl.length) {
					return false;
				}

				bool automaticForm;

				foreach(attr; __traits(getAttributes, overload))
					static if(is(attr == AddTrailingSlash)) {
						if(remainingUrl is null) {
							cgi.setResponseLocation(cgi.pathInfo ~ "/");
							return true;
						}
					} else static if(is(attr == RemoveTrailingSlash)) {
						if(remainingUrl !is null) {
							cgi.setResponseLocation(cgi.pathInfo[0 .. lastIndexOf(cgi.pathInfo, "/")]);
							return true;
						}

					} else static if(__traits(isSame, AutomaticForm, attr)) {
						automaticForm = true;
					}

				auto format = presenter.desiredFormat(cgi, defaultFormat!overload());
				auto wantsFormFormat = format.startsWith("form-");

				if(cgi.requestMethod == Cgi.RequestMethod.OPTIONS) {
					if(effectiveRequestMethod == Cgi.RequestMethod.OPTIONS) {
						// if we actually got a hit on an OPTIONS handler, we DO want to call it, and thus do NOT return early

						// thus this space is intentionally left blank
					} else {
						// but otherwise, on an OPTIONS request, we do NOT want to actually all the method, just construct the
						// object that contains it (and hopefully that is the object we care about), which was done by the factory
						// just now, so we can just return true, signaling we handled it to the caller but doing nothing more.

						auto requestedCorsMethod = cgi.requestHeaders.get("access-control-request-method", null);
						if(requestedCorsMethod !is null) {
							// if there was a specific method requested, we want to match that one specifically
							// so we construct the right object
							if(requestedCorsMethod.toUpper == to!string(effectiveRequestMethod)) {
								T obj = objFactory(cgi, presenter, remainingUrl, subresourceId);
								return true;
							} else {
								return false;
							}
						} else {
							// otherwise, just take the first hit we get
							T obj = objFactory(cgi, presenter, remainingUrl, subresourceId);
							return true;
						}
						assert(0);
					}
				}

				T obj = objFactory(cgi, presenter, remainingUrl, subresourceId);
				if(obj is null || cgi.closed)
					return true;

				// yes, i need to spell out R and P here or else it will just give me the address of the first overload, not the specific overload im requesting
				scope R delegate(P) overloadDg = &(__traits(getOverloads, obj, methodName)[overloadIdx]);

				if(wantsFormFormat || (automaticForm && cgi.requestMethod == Cgi.RequestMethod.GET)) {
					// Should I still show the form on a json thing? idk...
					auto ret = presenter.createAutomaticFormForFunction!(overload)(overloadDg);
					presenter.presentSuccessfulReturn(cgi, ret, presenter.methodMeta!(overload), wantsFormFormat ? format["form_".length .. $] : "html");
					return true;
				}

				if(!cgi.closed)
				try {
					// a void return (or typeof(null) lol) means you, the user, is doing it yourself. Gives full control.
					auto ret = callFromCgi!(overload)(overloadDg, cgi);
					presenter.presentSuccessfulReturn(cgi, ret, presenter.methodMeta!overload, format);
				} catch(Throwable t) {
					// presenter.presentExceptionAsHtml!(__traits(getOverloads, obj, methodName)[idx])(cgi, t, &(__traits(getOverloads, obj, methodName)[idx]));
					presenter.presentExceptionalReturn(cgi, t, presenter.methodMeta!overload, format);
				}
				return true;
			//}}

			//cgi.header("Accept: POST"); // FIXME list the real thing
			//cgi.setResponseStatus("405 Method Not Allowed"); // again, not exactly, but sort of. no overload matched our args, almost certainly due to http verb filtering.
			//return true;
			}
		}
	}

	static bool internalHandlerWithObject(T, Presenter)(Cgi.RequestMethod effectiveRequestMethod, scope T delegate(Cgi cgi, Presenter presenter, string remainingUrl, string subresourceId) objFactory, string subresourceId, string remainingUrl, Cgi cgi, Presenter presenter) {
		/+
			Overload rules:
				Any unique combination of HTTP verb and url path can be dispatched to function overloads
				statically.

				Moreover, some args vs no args can be overloaded dynamically.
		+/

		auto methodNameFromUrl = nextPieceFromSlash(remainingUrl);
		/+
		auto orig = remainingUrl;
		assert(0,
			(orig is null ? "__null" : orig)
			~ " .. " ~
			(methodNameFromUrl is null ? "__null" : methodNameFromUrl));
		+/

		if(methodNameFromUrl is null)
			methodNameFromUrl = "__null";

		string hack = to!string(effectiveRequestMethod) ~ " " ~ methodNameFromUrl;

		if(remainingUrl.length)
			hack ~= "/";

		bool hit = false;
		sw: switch(hack) {
			foreach(methodName; __traits(derivedMembers, T))
			static if(methodName != "__ctor")
			foreach(idx, overload; __traits(getOverloads, T, methodName)) {
				static if(is(typeof(overload) P == __parameters))
				static if(is(typeof(overload) R == return))
				static if(__traits(getProtection, overload) == "public" || __traits(getProtection, overload) == "export")
				static foreach(urlNameForMethod; urlNamesForMethod!(overload, urlify(methodName))) {
				case urlNameForMethod:
					hit = apiObjectMethodCaller!(T, methodName, idx)(effectiveRequestMethod, remainingUrl, subresourceId, cgi, objFactory, presenter);
					break sw;
				}
			}
			case "GET script.js":
				if(cgi.requestMethod != Cgi.RequestMethod.OPTIONS)
					presenter.serveScriptJs(cgi);
				hit = true;
				break sw;
			case "GET script.js.map":
				if(cgi.requestMethod != Cgi.RequestMethod.OPTIONS)
					presenter.serveScriptJsMap(cgi);
				hit = true;
				break sw;
			case "GET style.css":
				if(cgi.requestMethod != Cgi.RequestMethod.OPTIONS)
					presenter.serveStyleCss(cgi);
				hit = true;
				break sw;
			case "GET style.css.map":
				if(cgi.requestMethod != Cgi.RequestMethod.OPTIONS)
					presenter.serveStyleCssMap(cgi);
				hit = true;
				break sw;
			default:
				hit = false;
		}

		return hit;
	}
	return DispatcherDefinition!(internalHandler, typeof(null), apiMetadataFactory!T)(urlPrefix, false, null);
}

string base64VlqEncode(int i) {
	uint toEncode;
	bool isNegative;
	if(i < 0) {
		toEncode = -i;
		isNegative = true;
	} else {
		toEncode = i;
	}

	toEncode <<= 1;
	if(isNegative)
		toEncode |= 1;

	char[16] buffer = 0;
	int bufferPos = 0;

	do {
		auto n = toEncode & 0b11111;
		toEncode >>= 5;

		if(toEncode)
			n |= 32; // continuation bit

		buffer[bufferPos++] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"[n];
	} while(toEncode);

	return buffer[0 .. bufferPos].idup;
}

string defaultFormat(alias method)() {
	bool nonConstConditionForWorkingAroundASpuriousDmdWarning = true;
	foreach(attr; __traits(getAttributes, method)) {
		static if(is(typeof(attr) == DefaultFormat)) {
			if(nonConstConditionForWorkingAroundASpuriousDmdWarning)
				return attr.value;
		}
	}
	return null;
}

struct Paginated(T) {
	T[] items;
	string nextPageUrl;
}

template urlNamesForMethod(alias method, string default_) {
	string[] helper() {
		auto verb = Cgi.RequestMethod.GET;
		bool foundVerb = false;
		bool foundNoun = false;

		string def = default_;

		bool hasAutomaticForm = false;

		foreach(attr; __traits(getAttributes, method)) {
			static if(is(typeof(attr) == Cgi.RequestMethod)) {
				verb = attr;
				if(verb == Cgi.RequestMethod.HEAD)
					assert(0, "Explicit HEAD handlers will never be called; it calls the GET handler instead and discards the returned body.");
				if(verb == Cgi.RequestMethod.QUERY)
					assert(0, "Explicit QUERY handlers will never be called; it calls the GET handler instead using the passed body variables.");
				if(foundVerb)
					assert(0, "Multiple http verbs on one function is not currently supported");
				foundVerb = true;
			}
			static if(is(typeof(attr) == UrlName)) {
				if(foundNoun)
					assert(0, "Multiple url names on one function is not currently supported");
				foundNoun = true;
				def = attr.name;
			}
			static if(__traits(isSame, attr, AutomaticForm)) {
				hasAutomaticForm = true;
			}
		}

		if(def is null)
			def = "__null";

		string[] ret;

		static if(is(typeof(method) R == return)) {
			static if(is(R : WebObject)) {
				def ~= "/";
				foreach(v; __traits(allMembers, Cgi.RequestMethod))
					ret ~= v ~ " " ~ def;
			} else {
				if(hasAutomaticForm) {
					ret ~= "GET " ~ def;
					ret ~= "POST " ~ def;
					// handled as special cases at the dispatch site
					//ret ~= "QUERY " ~ def;
					//ret ~= "HEAD " ~ def;
				} else {
					ret ~= to!string(verb) ~ " " ~ def;
					// handled as special cases at the dispatch site
					/+
					if(verb == Cgi.RequestMethod.GET) {
						ret ~= "QUERY " ~ def;
						ret ~= "HEAD " ~ def;
					}
					+/
				}
			}
		} else static assert(0);

		return ret;
	}
	enum urlNamesForMethod = helper();
}


	enum AccessCheck {
		allowed,
		denied,
		nonExistant,
	}

	enum Operation {
		show,
		create,
		replace,
		remove,
		update
	}

	enum UpdateResult {
		accessDenied,
		noSuchResource,
		success,
		failure,
		unnecessary
	}

	enum ValidationResult {
		valid,
		invalid
	}


/++
	The base of all REST objects, to be used with [serveRestObject] and [serveRestCollectionOf].

	WARNING: this is not stable.
+/
class RestObject(CRTP) : WebObject {

	import arsd.dom;
	import arsd.jsvar;

	/// Prepare the object to be shown.
	void show() {}
	/// ditto
	void show(string urlId) {
		load(urlId);
		show();
	}

	/// Override this to provide access control to this object.
	AccessCheck accessCheck(string urlId, Operation operation) {
		return AccessCheck.allowed;
	}

	ValidationResult validate() {
		// FIXME
		return ValidationResult.valid;
	}

	string getUrlSlug() {
		import std.conv;
		static if(is(typeof(CRTP.id)))
			return to!string((cast(CRTP) this).id);
		else
			return null;
	}

	// The functions with more arguments are the low-level ones,
	// they forward to the ones with fewer arguments by default.

	// POST on a parent collection - this is called from a collection class after the members are updated
	/++
		Given a populated object, this creates a new entry. Returns the url identifier
		of the new object.
	+/
	string create(scope void delegate() applyChanges) {
		applyChanges();
		save();
		return getUrlSlug();
	}

	void replace() {
		save();
	}
	void replace(string urlId, scope void delegate() applyChanges) {
		load(urlId);
		applyChanges();
		replace();
	}

	void update(string[] fieldList) {
		save();
	}
	void update(string urlId, scope void delegate() applyChanges, string[] fieldList) {
		load(urlId);
		applyChanges();
		update(fieldList);
	}

	void remove() {}

	void remove(string urlId) {
		load(urlId);
		remove();
	}

	abstract void load(string urlId);
	abstract void save();

	Element toHtml(Presenter)(Presenter presenter) {
		import arsd.dom;
		import std.conv;
		auto obj = cast(CRTP) this;
		auto div = Element.make("div");
		div.addClass("Dclass_" ~ CRTP.stringof);
		div.dataset.url = getUrlSlug();
		bool first = true;
		foreach(idx, memberName; __traits(derivedMembers, CRTP))
		static if(__traits(compiles, __traits(getMember, obj, memberName).offsetof)) {
			if(!first) div.addChild("br"); else first = false;
			div.appendChild(presenter.formatReturnValueAsHtml(__traits(getMember, obj, memberName)));
		}
		return div;
	}

	var toJson() {
		import arsd.jsvar;
		var v = var.emptyObject();
		auto obj = cast(CRTP) this;
		foreach(idx, memberName; __traits(derivedMembers, CRTP))
		static if(__traits(compiles, __traits(getMember, obj, memberName).offsetof)) {
			v[memberName] = __traits(getMember, obj, memberName);
		}
		return v;
	}

	/+
	auto structOf(this This) {

	}
	+/
}

// FIXME XSRF token, prolly can just put in a cookie and then it needs to be copied to header or form hidden value
// https://use-the-index-luke.com/sql/partial-results/fetch-next-page

/++
	Base class for REST collections.
+/
class CollectionOf(Obj) : RestObject!(CollectionOf) {
	/// You might subclass this and use the cgi object's query params
	/// to implement a search filter, for example.
	///
	/// FIXME: design a way to auto-generate that form
	/// (other than using the WebObject thing above lol
	// it'll prolly just be some searchParams UDA or maybe an enum.
	//
	// pagination too perhaps.
	//
	// and sorting too
	IndexResult index() { return IndexResult.init; }

	string[] sortableFields() { return null; }
	string[] searchableFields() { return null; }

	struct IndexResult {
		Obj[] results;

		string[] sortableFields;

		string previousPageIdentifier;
		string nextPageIdentifier;
		string firstPageIdentifier;
		string lastPageIdentifier;

		int numberOfPages;
	}

	override string create(scope void delegate() applyChanges) { assert(0); }
	override void load(string urlId) { assert(0); }
	override void save() { assert(0); }
	override void show() {
		index();
	}
	override void show(string urlId) {
		show();
	}

	/// Proxy POST requests (create calls) to the child collection
	alias PostProxy = Obj;
}

/++
	Serves a REST object, similar to a Ruby on Rails resource.

	You put data members in your class. cgi.d will automatically make something out of those.

	It will call your constructor with the ID from the URL. This may be null.
	It will then populate the data members from the request.
	It will then call a method, if present, telling what happened. You don't need to write these!
	It finally returns a reply.

	Your methods are passed a list of fields it actually set.

	The URL mapping - despite my general skepticism of the wisdom - matches up with what most REST
	APIs I have used seem to follow. (I REALLY want to put trailing slashes on it though. Works better
	with relative linking. But meh.)

	GET /items -> index. all values not set.
	GET /items/id -> get. only ID will be set, other params ignored.
	POST /items -> create. values set as given
	PUT /items/id -> replace. values set as given
		or POST /items/id with cgi.post["_method"] (thus urlencoded or multipart content-type) set to "PUT" to work around browser/html limitation
		a GET with cgi.get["_method"] (in the url) set to "PUT" will render a form.
	PATCH /items/id -> update. values set as given, list of changed fields passed
		or POST /items/id with cgi.post["_method"] == "PATCH"
	DELETE /items/id -> destroy. only ID guaranteed to be set
		or POST /items/id with cgi.post["_method"] == "DELETE"

	Following the stupid convention, there will never be a trailing slash here, and if it is there, it will
	redirect you away from it.

	API clients should set the `Accept` HTTP header to application/json or the cgi.get["_format"] = "json" var.

	I will also let you change the default, if you must.

	// One add-on is validation. You can issue a HTTP GET to a resource with _method = VALIDATE to check potential changes.

	You can define sub-resources on your object inside the object. These sub-resources are also REST objects
	that follow the same thing. They may be individual resources or collections themselves.

	Your class is expected to have at least the following methods:

	FIXME: i kinda wanna add a routes object to the initialize call

	create
		Create returns the new address on success, some code on failure.
	show
	index
	update
	remove

	You will want to be able to customize the HTTP, HTML, and JSON returns but generally shouldn't have to - the defaults
	should usually work. The returned JSON will include a field "href" on all returned objects along with "id". Or omething like that.

	Usage of this function will add a dependency on [arsd.dom] and [arsd.jsvar].

	NOT IMPLEMENTED


	Really, a collection is a resource with a bunch of subresources.

		GET /items
			index because it is GET on the top resource

		GET /items/foo
			item but different than items?

		class Items {

		}

	... but meh, a collection can be automated. not worth making it
	a separate thing, let's look at a real example. Users has many
	items and a virtual one, /users/current.

	the individual users have properties and two sub-resources:
	session, which is just one, and comments, a collection.

	class User : RestObject!() { // no parent
		int id;
		string name;

		// the default implementations of the urlId ones is to call load(that_id) then call the arg-less one.
		// but you can override them to do it differently.

		// any member which is of type RestObject can be linked automatically via href btw.

		void show() {}
		void show(string urlId) {} // automated! GET of this specific thing
		void create() {} // POST on a parent collection - this is called from a collection class after the members are updated
		void replace(string urlId) {} // this is the PUT; really, it just updates all fields.
		void update(string urlId, string[] fieldList) {} // PATCH, it updates some fields.
		void remove(string urlId) {} // DELETE

		void load(string urlId) {} // the default implementation of show() populates the id, then

		this() {}

		mixin Subresource!Session;
		mixin Subresource!Comment;
	}

	class Session : RestObject!() {
		// the parent object may not be fully constructed/loaded
		this(User parent) {}

	}

	class Comment : CollectionOf!Comment {
		this(User parent) {}
	}

	class Users : CollectionOf!User {
		// but you don't strictly need ANYTHING on a collection; it will just... collect. Implement the subobjects.
		void index() {} // GET on this specific thing; just like show really, just different name for the different semantics.
		User create() {} // You MAY implement this, but the default is to create a new object, populate it from args, and then call create() on the child
	}

+/
auto serveRestObject(T)(string urlPrefix) {
	assert(urlPrefix[0] == '/');
	assert(urlPrefix[$ - 1] != '/', "Do NOT use a trailing slash on REST objects.");
	static bool internalHandler(Presenter)(string urlPrefix, Cgi cgi, Presenter presenter, immutable void* details) {
		string url = cgi.pathInfo[urlPrefix.length .. $];

		if(url.length && url[$ - 1] == '/') {
			// remove the final slash...
			cgi.setResponseLocation(cgi.scriptName ~ cgi.pathInfo[0 .. $ - 1]);
			return true;
		}

		return restObjectServeHandler!T(cgi, presenter, url);
	}
	return DispatcherDefinition!internalHandler(urlPrefix, false, null);
}

/+
/// Convenience method for serving a collection. It will be named the same
/// as type T, just with an s at the end. If you need any further, just
/// write the class yourself.
auto serveRestCollectionOf(T)(string urlPrefix) {
	assert(urlPrefix[0] == '/');
	mixin(`static class `~T.stringof~`s : CollectionOf!(T) {}`);
	return serveRestObject!(mixin(T.stringof ~ "s"))(urlPrefix);
}
+/

bool restObjectServeHandler(T, Presenter)(Cgi cgi, Presenter presenter, string url) {
	string urlId = null;
	if(url.length && url[0] == '/') {
		// asking for a subobject
		urlId = url[1 .. $];
		foreach(idx, ch; urlId) {
			if(ch == '/') {
				urlId = urlId[0 .. idx];
				break;
			}
		}
	}

	// FIXME handle other subresources

	static if(is(T : CollectionOf!(C), C)) {
		if(urlId !is null) {
			return restObjectServeHandler!(C, Presenter)(cgi, presenter, url); // FIXME?  urlId);
		}
	}

	// FIXME: support precondition failed, if-modified-since, expectation failed, etc.

	auto obj = new T();
	// FIXME: populate reflection info delegates


	// FIXME: I am not happy with this.
	switch(urlId) {
		case "script.js":
			cgi.setResponseContentType("text/javascript");
			cgi.gzipResponse = true;
			cgi.setResponseExpiresRelative(60 * 3);
			cgi.write(presenter.script(), true);
			return true;
		case "style.css":
			cgi.setResponseContentType("text/css");
			cgi.gzipResponse = true;
			cgi.setResponseExpiresRelative(60 * 3);
			cgi.write(presenter.style(), true);
			return true;
		default:
			// intentionally blank
	}




	static void applyChangesTemplate(Obj)(Cgi cgi, Obj obj) {
		foreach(idx, memberName; __traits(derivedMembers, Obj))
		static if(__traits(compiles, __traits(getMember, obj, memberName).offsetof)) {
			__traits(getMember, obj, memberName) = cgi.request(memberName, __traits(getMember, obj, memberName));
		}
	}
	void applyChanges() {
		applyChangesTemplate(cgi, obj);
	}

	string[] modifiedList;

	void writeObject(bool addFormLinks) {
		if(cgi.request("format") == "json") {
			cgi.setResponseContentType("application/json");
			cgi.write(obj.toJson().toString, true);
		} else {
			auto container = presenter.htmlContainer(cgi);
			if(addFormLinks) {
				static if(is(T : CollectionOf!(C), C))
				container.appendHtml(`
					<form>
						<button type="submit" name="_method" value="POST">Create New</button>
					</form>
				`);
				else
				container.appendHtml(`
					<a href="..">Back</a>
					<form>
						<button type="submit" name="_method" value="PATCH">Edit</button>
						<button type="submit" name="_method" value="DELETE">Delete</button>
					</form>
				`);
			}
			container.appendChild(obj.toHtml(presenter));
			cgi.write(container.parentDocument.toString, true);
		}
	}

	// FIXME: I think I need a set type in here....
	// it will be nice to pass sets of members.

	try
	switch(cgi.requestMethod) {
		case Cgi.RequestMethod.QUERY:
		QUERY:
		case Cgi.RequestMethod.GET:
			// I could prolly use template this parameters in the implementation above for some reflection stuff.
			// sure, it doesn't automatically work in subclasses... but I instantiate here anyway...

			// automatic forms here for usable basic auto site from browser.
			// even if the format is json, it could actually send out the links and formats, but really there i'ma be meh.
			switch(cgi.request("_method", "GET")) {
				case "GET":
				case "QUERY":
					static if(is(T : CollectionOf!(C), C)) {
						auto results = obj.index();
						if(cgi.request("format", "html") == "html") {
							auto container = presenter.htmlContainer(cgi);
							auto html = presenter.formatReturnValueAsHtml(results.results);
							container.appendHtml(`
								<form>
									<button type="submit" name="_method" value="POST">Create New</button>
								</form>
							`);

							container.appendChild(html);
							cgi.write(container.parentDocument.toString, true);
						} else {
							cgi.setResponseContentType("application/json");
							import arsd.jsvar;
							var json = var.emptyArray;
							foreach(r; results.results) {
								var o = var.emptyObject;
								foreach(idx, memberName; __traits(derivedMembers, typeof(r)))
								static if(__traits(compiles, __traits(getMember, r, memberName).offsetof)) {
									o[memberName] = __traits(getMember, r, memberName);
								}

								json ~= o;
							}
							cgi.write(json.toJson(), true);
						}
					} else {
						obj.show(urlId);
						writeObject(true);
					}
				break;
				case "PATCH":
					obj.load(urlId);
				goto case;
				case "PUT":
				case "POST":
					// an editing form for the object
					auto container = presenter.htmlContainer(cgi);
					static if(__traits(compiles, () { auto o = new obj.PostProxy(); })) {
						auto form = (cgi.request("_method") == "POST") ? presenter.createAutomaticFormForObject(new obj.PostProxy()) : presenter.createAutomaticFormForObject(obj);
					} else {
						auto form = presenter.createAutomaticFormForObject(obj);
					}
					form.attrs.method = "POST";
					form.setValue("_method", cgi.request("_method", "GET"));
					container.appendChild(form);
					cgi.write(container.parentDocument.toString(), true);
				break;
				case "DELETE":
					// FIXME: a delete form for the object (can be phrased "are you sure?")
					auto container = presenter.htmlContainer(cgi);
					container.appendHtml(`
						<form method="POST">
							Are you sure you want to delete this item?
							<input type="hidden" name="_method" value="DELETE" />
							<input type="submit" value="Yes, Delete It" />
						</form>

					`);
					cgi.write(container.parentDocument.toString(), true);
				break;
				default:
					cgi.write("bad method\n", true);
			}
		break;
		case Cgi.RequestMethod.POST:
			// this is to allow compatibility with HTML forms
			switch(cgi.request("_method", "POST")) {
				case "PUT":
					goto PUT;
				case "PATCH":
					goto PATCH;
				case "DELETE":
					goto DELETE;
				case "QUERY":
					goto QUERY;
				case "POST":
					static if(__traits(compiles, () { auto o = new obj.PostProxy(); })) {
						auto p = new obj.PostProxy();
						void specialApplyChanges() {
							applyChangesTemplate(cgi, p);
						}
						string n = p.create(&specialApplyChanges);
					} else {
						string n = obj.create(&applyChanges);
					}

					auto newUrl = cgi.scriptName ~ cgi.pathInfo ~ "/" ~ n;
					cgi.setResponseLocation(newUrl);
					cgi.setResponseStatus("201 Created");
					cgi.write(`The object has been created.`);
				break;
				default:
					cgi.write("bad method\n", true);
			}
			// FIXME this should be valid on the collection, but not the child....
			// 303 See Other
		break;
		case Cgi.RequestMethod.PUT:
		PUT:
			obj.replace(urlId, &applyChanges);
			writeObject(false);
		break;
		case Cgi.RequestMethod.PATCH:
		PATCH:
			obj.update(urlId, &applyChanges, modifiedList);
			writeObject(false);
		break;
		case Cgi.RequestMethod.DELETE:
		DELETE:
			obj.remove(urlId);
			cgi.setResponseStatus("204 No Content");
		break;
		default:
			// FIXME: OPTIONS, HEAD
	}
	catch(Throwable t) {
		presenter.presentExceptionAsHtml(cgi, t);
	}

	return true;
}

/+
struct SetOfFields(T) {
	private void[0][string] storage;
	void set(string what) {
		//storage[what] =
	}
	void unset(string what) {}
	void setAll() {}
	void unsetAll() {}
	bool isPresent(string what) { return false; }
}
+/

/+
enum readonly;
enum hideonindex;
+/

/++
	Returns true if I recommend gzipping content of this type. You might
	want to call it from your Presenter classes before calling cgi.write.

	---
	cgi.setResponseContentType(yourContentType);
	cgi.gzipResponse = gzipRecommendedForContentType(yourContentType);
	cgi.write(yourData, true);
	---

	This is used internally by [serveStaticFile], [serveStaticFileDirectory], [serveStaticData], and maybe others I forgot to update this doc about.


	The implementation considers text content to be recommended to gzip. This may change, but it seems reasonable enough for now.

	History:
		Added January 28, 2023 (dub v11.0)
+/
bool gzipRecommendedForContentType(string contentType) {
	if(contentType.startsWith("text/"))
		return true;
	if(contentType.startsWith("application/javascript"))
		return true;

	return false;
}

/++
	Serves a static file. To be used with [dispatcher].

	See_Also: [serveApi], [serveRestObject], [dispatcher], [serveRedirect]
+/
auto serveStaticFile(string urlPrefix, string filename = null, string contentType = null) {
// https://baus.net/on-tcp_cork/
// man 2 sendfile
	assert(urlPrefix[0] == '/');
	if(filename is null)
		filename = decodeUriComponent(urlPrefix[1 .. $]); // FIXME is this actually correct?
	if(contentType is null) {
		contentType = contentTypeFromFileExtension(filename);
	}

	static struct DispatcherDetails {
		string filename;
		string contentType;
	}

	static bool internalHandler(string urlPrefix, Cgi cgi, Object presenter, DispatcherDetails details) {
		if(details.contentType.indexOf("image/") == 0 || details.contentType.indexOf("audio/") == 0)
			cgi.setCache(true);
		cgi.setResponseContentType(details.contentType);
		cgi.gzipResponse = gzipRecommendedForContentType(details.contentType);
		cgi.write(std.file.read(details.filename), true);
		return true;
	}
	return DispatcherDefinition!(internalHandler, DispatcherDetails)(urlPrefix, true, DispatcherDetails(filename, contentType));
}

string contentTypeFromFileExtension(string filename) {
	import arsd.core;
	return FilePath(filename).contentTypeFromFileExtension();
}

/// This serves a directory full of static files, figuring out the content-types from file extensions.
/// It does not let you to descend into subdirectories (or ascend out of it, of course)
auto serveStaticFileDirectory(string urlPrefix, string directory = null, bool recursive = false) {
	assert(urlPrefix[0] == '/');
	assert(urlPrefix[$-1] == '/');

	static struct DispatcherDetails {
		string directory;
		bool recursive;
	}

	if(directory is null)
		directory = urlPrefix[1 .. $];

	if(directory.length == 0)
		directory = "./";

	assert(directory[$-1] == '/');

	static bool internalHandler(string urlPrefix, Cgi cgi, Object presenter, DispatcherDetails details) {
		auto file = decodeUriComponent(cgi.pathInfo[urlPrefix.length .. $]); // FIXME: is this actually correct

		if(details.recursive) {
			// never allow a backslash since it isn't in a typical url anyway and makes the following checks easier
			if(file.indexOf("\\") != -1)
				return false;

			import std.path;

			file = std.path.buildNormalizedPath(file);
			enum upOneDir = ".." ~ std.path.dirSeparator;

			// also no point doing any kind of up directory things since that makes it more likely to break out of the parent
			if(file == ".." || file.startsWith(upOneDir))
				return false;
			if(std.path.isAbsolute(file))
				return false;

			// FIXME: if it has slashes and stuff, should we redirect to the canonical resource? or what?

			// once it passes these filters it is probably ok.
		} else {
			if(file.indexOf("/") != -1 || file.indexOf("\\") != -1)
				return false;
		}

		if(file.length == 0)
			return false;

		auto contentType = contentTypeFromFileExtension(file);

		auto fn = details.directory ~ file;
		if(std.file.exists(fn)) {
			//if(contentType.indexOf("image/") == 0)
				//cgi.setCache(true);
			//else if(contentType.indexOf("audio/") == 0)
				cgi.setCache(true);
			cgi.setResponseContentType(contentType);
			cgi.gzipResponse = gzipRecommendedForContentType(contentType);
			cgi.write(std.file.read(fn), true);
			return true;
		} else {
			return false;
		}
	}

	return DispatcherDefinition!(internalHandler, DispatcherDetails)(urlPrefix, false, DispatcherDetails(directory, recursive));
}

/++
	Redirects one url to another

	See_Also: [dispatcher], [serveStaticFile]
+/
auto serveRedirect(string urlPrefix, string redirectTo, int code = 303) {
	assert(urlPrefix[0] == '/');
	static struct DispatcherDetails {
		string redirectTo;
		string code;
	}

	static bool internalHandler(string urlPrefix, Cgi cgi, Object presenter, DispatcherDetails details) {
		cgi.setResponseLocation(details.redirectTo, true, details.code);
		return true;
	}


	return DispatcherDefinition!(internalHandler, DispatcherDetails)(urlPrefix, true, DispatcherDetails(redirectTo, getHttpCodeText(code)));
}

/// Used exclusively with `dispatchTo`
struct DispatcherData(Presenter) {
	Cgi cgi; /// You can use this cgi object.
	Presenter presenter; /// This is the presenter from top level, and will be forwarded to the sub-dispatcher.
	size_t pathInfoStart; /// This is forwarded to the sub-dispatcher. It may be marked private later, or at least read-only.
}

/++
	Dispatches the URL to a specific function.
+/
auto handleWith(alias handler)(string urlPrefix) {
	// cuz I'm too lazy to do it better right now
	static class Hack : WebObject {
		static import std.traits;
		static if(is(typeof(handler) Params == __parameters))
		@(__traits(getAttributes, handler))
		@UrlName("")
		auto handle(Params args) {
			return handler(args);
		}
	}

	return urlPrefix.serveApiInternal!Hack;
}

/++
	Dispatches the URL (and anything under it) to another dispatcher function. The function should look something like this:

	---
	bool other(DD)(DD dd) {
		return dd.dispatcher!(
			"/whatever".serveRedirect("/success"),
			"/api/".serveApi!MyClass
		);
	}
	---

	The `DD` in there will be an instance of [DispatcherData] which you can inspect, or forward to another dispatcher
	here. It is a template to account for any Presenter type, so you can do compile-time analysis in your presenters.
	Or, of course, you could just use the exact type in your own code.

	You return true if you handle the given url, or false if not. Just returning the result of [dispatcher] will do a
	good job.


+/
auto dispatchTo(alias handler)(string urlPrefix) {
	assert(urlPrefix[0] == '/');
	assert(urlPrefix[$-1] != '/');
	static bool internalHandler(Presenter)(string urlPrefix, Cgi cgi, Presenter presenter, const void* details) {
		return handler(DispatcherData!Presenter(cgi, presenter, urlPrefix.length));
	}

	return DispatcherDefinition!(internalHandler)(urlPrefix, false, null);
}

/++
	See [serveStaticFile] if you want to serve a file off disk.

	History:
		Originally added October 31, 2021

		Suggested download overload added January 28, 2023 (dub v11.0)

		Two overloads merged on October 24, 2026
+/
auto serveStaticData(string urlPrefix, immutable(void)[] data, string contentType = null, string filenameToSuggestAsDownload = null) {
	assert(urlPrefix[0] == '/');

	if(contentType is null) {
		contentType = contentTypeFromFileExtension(urlPrefix);
	}

	static struct DispatcherDetails {
		immutable(void)[] data;
		string contentType;
		string filenameToSuggestAsDownload;
	}

	static bool internalHandler(string urlPrefix, Cgi cgi, Object presenter, DispatcherDetails details) {
		cgi.setCache(true);
		cgi.setResponseContentType(details.contentType);
		if(details.filenameToSuggestAsDownload.length)
    			cgi.header("Content-Disposition: attachment; filename=\""~details.filenameToSuggestAsDownload~"\"");
		cgi.gzipResponse = gzipRecommendedForContentType(details.contentType);
		cgi.write(details.data, true);
		return true;
	}
	return DispatcherDefinition!(internalHandler, DispatcherDetails)(urlPrefix, true, DispatcherDetails(data, contentType, filenameToSuggestAsDownload));
}

/++
	Placeholder for use with [dispatchSubsection]'s `NewPresenter` argument to indicate you want to keep the parent's presenter.

	History:
		Added January 28, 2023 (dub v11.0)
+/
alias KeepExistingPresenter = typeof(null);

/++
	For use with [dispatchSubsection]. Calls your filter with the request and if your filter returns false,
	this issues the given errorCode and stops processing.

	---
		bool hasAdminPermissions(Cgi cgi) {
			return true;
		}

		mixin DispatcherMain!(
			"/admin".dispatchSubsection!(
				passFilterOrIssueError!(hasAdminPermissions, 403),
				KeepExistingPresenter,
				"/".serveApi!AdminFunctions
			)
		);
	---

	History:
		Added January 28, 2023 (dub v11.0)
+/
template passFilterOrIssueError(alias filter, int errorCode) {
	bool passFilterOrIssueError(DispatcherDetails)(DispatcherDetails dd) {
		if(filter(dd.cgi))
			return true;
		dd.presenter.renderBasicError(dd.cgi, errorCode);
		return false;
	}
}

/++
	Allows for a subsection of your dispatched urls to be passed through other a pre-request filter, optionally pick up an new presenter class,
	and then be dispatched to their own handlers.

	---
	/+
	// a long-form filter function
	bool permissionCheck(DispatcherData)(DispatcherData dd) {
		// you are permitted to call mutable methods on the Cgi object
		// Note if you use a Cgi subclass, you can try dynamic casting it back to your custom type to attach per-request data
		// though much of the request is immutable so there's only so much you're allowed to do to modify it.

		if(checkPermissionOnRequest(dd.cgi)) {
			return true; // OK, allow processing to continue
		} else {
			dd.presenter.renderBasicError(dd.cgi, 403); // reply forbidden to the requester
			return false; // and stop further processing into this subsection
		}
	}
	+/

	// but you can also do short-form filters:

	bool permissionCheck(Cgi cgi) {
		return ("ok" in cgi.get) !is null;
	}

	// handler for the subsection
	class AdminClass : WebObject {
		int foo() { return 5; }
	}

	// handler for the main site
	class TheMainSite : WebObject {}

	mixin DispatcherMain!(
		"/admin".dispatchSubsection!(
			// converts our short-form filter into a long-form filter
			passFilterOrIssueError!(permissionCheck, 403),
			// can use a new presenter if wanted for the subsection
			KeepExistingPresenter,
			// and then provide child route dispatchers
			"/".serveApi!AdminClass
		),
		// and back to the top level
		"/".serveApi!TheMainSite
	);
	---

	Note you can encapsulate sections in files like this:

	---
	auto adminDispatcher(string urlPrefix) {
		return urlPrefix.dispatchSubsection!(
			....
		);
	}

	mixin DispatcherMain!(
		"/admin".adminDispatcher,
		// and so on
	)
	---

	If you want no filter, you can pass `(cgi) => true` as the filter to approve all requests.

	If you want to keep the same presenter as the parent, use [KeepExistingPresenter] as the presenter argument.


	History:
		Added January 28, 2023 (dub v11.0)
+/
auto dispatchSubsection(alias PreRequestFilter, NewPresenter, definitions...)(string urlPrefix) {
	assert(urlPrefix[0] == '/');
	assert(urlPrefix[$-1] != '/');
	static bool internalHandler(Presenter)(string urlPrefix, Cgi cgi, Presenter presenter, const void* details) {
		static if(!is(PreRequestFilter == typeof(null))) {
			if(!PreRequestFilter(DispatcherData!Presenter(cgi, presenter, urlPrefix.length)))
				return true; // we handled it by rejecting it
		}

		static if(is(NewPresenter == Presenter) || is(NewPresenter == typeof(null))) {
			return dispatcher!definitions(DispatcherData!Presenter(cgi, presenter, urlPrefix.length));
		} else {
			auto newPresenter = new NewPresenter();
			return dispatcher!(definitions(DispatcherData!NewPresenter(cgi, presenter, urlPrefix.length)));
		}
	}

	return DispatcherDefinition!(internalHandler)(urlPrefix, false, null);
}

/++
	A URL dispatcher.

	---
	if(cgi.dispatcher!(
		"/api/".serveApi!MyApiClass,
		"/objects/lol".serveRestObject!MyRestObject,
		"/file.js".serveStaticFile,
		"/admin/".dispatchTo!adminHandler
	)) return;
	---


	You define a series of url prefixes followed by handlers.

	You may want to do different pre- and post- processing there, for example,
	an authorization check and different page layout. You can use different
	presenters and different function chains. See [dispatchSubsection] for details.

	[dispatchTo] will send the request to another function for handling.
+/
template dispatcher(definitions...) {
	static foreach(definition; definitions)
		@(arsd.core.standalone) shared static this() @system {
			DispatcherMetadata.allMeta_ ~= definition.metadataFactory(definition.urlPrefix, definition.rejectFurther, definition.details);
		}


	bool dispatcher(Presenter)(Cgi cgi, Presenter presenterArg = null) {
		static if(is(Presenter == typeof(null))) {
			static class GenericWebPresenter : WebPresenter!(GenericWebPresenter) {}
			auto presenter = new GenericWebPresenter();
		} else
			alias presenter = presenterArg;

		return dispatcher(DispatcherData!(typeof(presenter))(cgi, presenter, 0));
	}

	bool dispatcher(DispatcherData)(DispatcherData dispatcherData) if(!is(DispatcherData : Cgi)) {
		// I can prolly make this more efficient later but meh.
		foreach(definition; definitions) {
			if(definition.rejectFurther) {
				if(dispatcherData.cgi.pathInfo[dispatcherData.pathInfoStart .. $] == definition.urlPrefix) {
					auto ret = definition.handler(
						dispatcherData.cgi.pathInfo[0 .. dispatcherData.pathInfoStart + definition.urlPrefix.length],
						dispatcherData.cgi, dispatcherData.presenter, definition.details);
					if(ret)
						return true;
				}
			} else if(
				dispatcherData.cgi.pathInfo[dispatcherData.pathInfoStart .. $].startsWith(definition.urlPrefix) &&
				// cgi.d dispatcher urls must be complete or have a /;
				// "foo" -> thing should NOT match "foobar", just "foo" or "foo/thing"
				(definition.urlPrefix[$-1] == '/' || (dispatcherData.pathInfoStart + definition.urlPrefix.length) == dispatcherData.cgi.pathInfo.length
				|| dispatcherData.cgi.pathInfo[dispatcherData.pathInfoStart + definition.urlPrefix.length] == '/')
				) {
				auto ret = definition.handler(
					dispatcherData.cgi.pathInfo[0 .. dispatcherData.pathInfoStart + definition.urlPrefix.length],
					dispatcherData.cgi, dispatcherData.presenter, definition.details);
				if(ret)
					return true;
			}
		}
		return false;
	}
}

private struct StackBuffer {
	char[1024] initial = void;
	char[] buffer;
	size_t position;

	this(int a) {
		buffer = initial[];
		position = 0;
	}

	void add(in char[] what) {
		if(position + what.length > buffer.length)
			buffer.length = position + what.length + 1024; // reallocate with GC to handle special cases
		buffer[position .. position + what.length] = what[];
		position += what.length;
	}

	void add(in char[] w1, in char[] w2, in char[] w3 = null) {
		add(w1);
		add(w2);
		add(w3);
	}

	void add(long v) {
		char[16] buffer = void;
		auto pos = buffer.length;
		bool negative;
		if(v < 0) {
			negative = true;
			v = -v;
		}
		do {
			buffer[--pos] = cast(char) (v % 10 + '0');
			v /= 10;
		} while(v);

		if(negative)
			buffer[--pos] = '-';

		auto res = buffer[pos .. $];

		add(res[]);
	}

	char[] get() @nogc {
		return buffer[0 .. position];
	}
}

// duplicated in http2.d
private static string getHttpCodeText(int code) pure nothrow @nogc {
	switch(code) {
		case 200: return "200 OK";
		case 201: return "201 Created";
		case 202: return "202 Accepted";
		case 203: return "203 Non-Authoritative Information";
		case 204: return "204 No Content";
		case 205: return "205 Reset Content";
		case 206: return "206 Partial Content";
		//
		case 300: return "300 Multiple Choices";
		case 301: return "301 Moved Permanently";
		case 302: return "302 Found";
		case 303: return "303 See Other";
		case 304: return "304 Not Modified";
		case 305: return "305 Use Proxy";
		case 307: return "307 Temporary Redirect";
		case 308: return "308 Permanent Redirect";

		//
		case 400: return "400 Bad Request";
		case 401: return "401 Unauthorized";
		case 402: return "402 Payment Required";
		case 403: return "403 Forbidden";
		case 404: return "404 Not Found";
		case 405: return "405 Method Not Allowed";
		case 406: return "406 Not Acceptable";
		case 407: return "407 Proxy Authentication Required";
		case 408: return "408 Request Timeout";
		case 409: return "409 Conflict";
		case 410: return "410 Gone";
		case 411: return "411 Length Required";
		case 412: return "412 Precondition Failed";
		case 413: return "413 Payload Too Large";
		case 414: return "414 URI Too Long";
		case 415: return "415 Unsupported Media Type";
		case 416: return "416 Range Not Satisfiable";
		case 417: return "417 Expectation Failed";
		case 418: return "418 I'm a teapot";
		case 421: return "421 Misdirected Request";
		case 422: return "422 Unprocessable Entity (WebDAV)";
		case 423: return "423 Locked (WebDAV)";
		case 424: return "424 Failed Dependency (WebDAV)";
		case 425: return "425 Too Early";
		case 426: return "426 Upgrade Required";
		case 428: return "428 Precondition Required";
		case 431: return "431 Request Header Fields Too Large";
		case 451: return "451 Unavailable For Legal Reasons";

		case 500: return "500 Internal Server Error";
		case 501: return "501 Not Implemented";
		case 502: return "502 Bad Gateway";
		case 503: return "503 Service Unavailable";
		case 504: return "504 Gateway Timeout";
		case 505: return "505 HTTP Version Not Supported";
		case 506: return "506 Variant Also Negotiates";
		case 507: return "507 Insufficient Storage (WebDAV)";
		case 508: return "508 Loop Detected (WebDAV)";
		case 510: return "510 Not Extended";
		case 511: return "511 Network Authentication Required";
		//
		default: assert(0, "Unsupported http code");
	}
}


/+
/++
	This is the beginnings of my web.d 2.0 - it dispatches web requests to a class object.

	It relies on jsvar.d and dom.d.


	You can get javascript out of it to call. The generated functions need to look
	like

	function name(a,b,c,d,e) {
		return _call("name", {"realName":a,"sds":b});
	}

	And _call returns an object you can call or set up or whatever.
+/
bool apiDispatcher()(Cgi cgi) {
	import arsd.jsvar;
	import arsd.dom;
}
+/
version(linux)
private extern(C) int eventfd (uint initval, int flags) nothrow @trusted @nogc;

void printBindings(string arg) {
	switch(arg) {
		case "d":
			writeln(DispatcherMetadata.dClientBindings());
		break;
		case "ts":
			writeln(DispatcherMetadata.typescriptBindings());
		break;
		case "js":
			writeln(DispatcherMetadata.javascriptBindings());
		break;
		default:
			throw new Exception("unknown language for binding " ~ arg);
	}
}

/*
Copyright: Adam D. Ruppe, 2008 - 2026
License:   [http://www.boost.org/LICENSE_1_0.txt|Boost License 1.0].
Authors: Adam D. Ruppe

	Copyright Adam D. Ruppe 2008 - 2026.
Distributed under the Boost Software License, Version 1.0.
   (See accompanying file LICENSE_1_0.txt or copy at
	http://www.boost.org/LICENSE_1_0.txt)
*/
