{
  globalBuildInputs ? [ ],
  globalNativeBuildInputs ? [ ],
  globalPropagatedBuildInputs ? [ ],
  globalCheckInputs ? [ ],
  globalDoCheck ? true,
  pkgs,
  nodejs ? pkgs.nodejs_20,
}:
let
  lib = pkgs.lib;
in
rec {
  parseYarnUnit =
    str:
    let
      lines = builtins.filter (line: line != "") (lib.strings.splitString "\n" str);

      header = builtins.elemAt lines 0;
      names = builtins.split ", " (builtins.replaceStrings [ ":" "\"" ] [ "" "" ] header);

      # Helper to extract value after key
      getValue =
        key:
        let
          # Find all lines that start with the key
          matches = builtins.filter (l: (builtins.match (key + ".*") l) != null) lines;
          line = if matches == [ ] then "" else builtins.elemAt matches 0;
        in
        # Remove the key and quotes to get the value
        builtins.replaceStrings [ key "\"" ] [ "" "" ] line;

      # Find index of 'dependencies:' if present
      depsStartIndex =
        let
          idxs = builtins.genList (i: i) (builtins.length lines);
          matches = builtins.filter (
            i: builtins.match ".*dependencies:.*" (builtins.elemAt lines i) != null
          ) idxs;
        in
        if matches == [ ] then null else builtins.elemAt matches 0;

      # Parse dependency lines that follow `dependencies:` (indented)
      deps =
        if depsStartIndex == null then
          { }
        else
          let
            depLines = builtins.filter (l: builtins.match "^  " l != null) (
              builtins.tail (builtins.drop depsStartIndex lines)
            );
            parseDep =
              l:
              let
                m = builtins.match ''*"([^"]+)" *"([^"]+)"'' l;
              in
              if m == null then
                null
              else
                {
                  name = builtins.elemAt m 0;
                  version = builtins.elemAt m 1;
                };
            depList = builtins.filter (x: x != null) (map parseDep depLines);
          in
          builtins.listToAttrs (
            map (d: {
              name = d.name;
              value = d.version;
            }) depList
          );
      trim =
        s:
        let
          # Matches optional leading/trailing whitespace
          m = builtins.match "[ \t\n\r]*(.*[^ \t\n\r])[ \t\n\r]*" s;
        in
        if m == null then "" else builtins.elemAt m 0;
    in
    {
      names = builtins.map (s: trim s) names;
      version = getValue "version";
      resolved = getValue "resolved";
      integrity = getValue "integrity";
      dependencies = deps;
    };

  buildYarnUnit =
    unit:
    let
      src = builtins.fetchTarball {
        url = unit.resolved;
        hash = unit.integrity;
      };

      name = builtins.elemAt unit.names 0;
    in
    {
      inherit unit src;

      derivation = pkgs.stdenv.mkDerivation {
        name = "${name}-${unit.version}";
        pname = name;
        version = unit.version;

        buildInputs = globalBuildInputs ++ [
          nodejs
        ];
        nativeBuildInputs = globalNativeBuildInputs ++ [ ];
        propagatedBuildInputs = globalPropagatedBuildInputs ++ [ ];
        checkInputs = globalCheckInputs;
        doCheck = globalDoCheck;

        buildPhase = ''
          tmp_dir=$(mktemp -d)
          cd $tmp_dir
          cp -rv $out/* .

        '';
      };
    };

  readYarnLockFile =
    path:
    let
      content = builtins.readFile path;
      # Normalize line endings in case the file has Windows CRLF
      normalized = builtins.replaceStrings [ "\r\n" ] [ "\n" ] content;
      # Split by double newline to get units
      units = lib.strings.splitString "\n\n" normalized;
      # Remove any empty units
      fullUnits = builtins.filter (u: u != "") units;
    in
    map parseYarnUnit fullUnits;

  buildYarnLockFile =
    path:
    let
      units = readYarnLockFile path;
    in
    map buildYarnUnit (builtins.tail units);

  # downloadYarnUnit = {
  #   url,
  #   sha256
  # }: builtins.fetchTarball {
  #   inherit url sha256;
  # };

}
