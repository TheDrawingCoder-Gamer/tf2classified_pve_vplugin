::all_convars <- []


class EConvars {
	options = null
	prefix = null
	last_options = ""

	constructor(prefix) {
		this.options = []
		this.prefix = prefix
		::all_convars.append(this)
	}

	function RegisterConvar(name, starting, desc, flags) {
		this.options.append(name)
		Convars.RegisterConvar(name, starting, desc, flags)
	}

	function Load() {
		local opts = FileToString(this.prefix + "_options.txt")
		if (opts != null) {
			foreach (line in split(opts, "\n")) {
				local kv = split(line, " ")
				if (kv.len() == 2 && this.options.find(kv[0]) != null) {
					Convars.SetValue(kv[0], kv[1])
				}
			}
		}
	}

	function Save() {
		local s = ""
		foreach (cv in this.options) {
			s += cv + " " + Convars.GetStr(cv) + "\n"
		}
		if (s != this.last_options) {
			StringToFile(this.prefix + "_options.txt", s)
			this.last_options = s
		}
	}
}




function SaveOptions() {
	foreach (cvars in ::all_convars) {
		cvars.Save()
	}
}
