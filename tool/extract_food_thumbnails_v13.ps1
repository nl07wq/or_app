param(
  [string]$Source = "assets/design_reference/food_thumbnail_v13/field_supply_food_thumbnails_v13.svg",
  [string]$Destination = "assets/images/food_thumbnail_v13"
)

# Extract only the illustration groups. The sheet's shadows, labels and
# surrounding layout are deliberately outside the extracted groups.
$ErrorActionPreference = "Stop"
[xml]$sheet = [IO.File]::ReadAllText((Resolve-Path $Source))
$ns = "http://www.w3.org/2000/svg"
Add-Type -AssemblyName PresentationCore, WindowsBase
$names = @("not_set","meat","fish","egg","dairy","grain","vegetable","fruit","snack","drink","condiment","protein","plate","soup","surimi","riceBall","noodles","bread","friedFood")
# Centers measured from the rendered illustration bounds at 4x. A common
# 84-unit square preserves the sheet's relative scale without its framing.
$centers = @("36,34.5","40.375,39","38.5,33.5","35,43","45.5,40.375","35.5,39.875","43.25,36.625","34.875,32.875","34,34","41,40.75","44.875,42.625","46.5,37.125","42,47.625","35,35.625","40.375,46","35.625,38","44,48.5","34.625,31.875","34.375,35.375")
$groups = @($sheet.DocumentElement.SelectNodes('./*[local-name()="g"]'))
if ($groups.Count -ne $names.Count) { throw "Unexpected illustration count" }
[IO.Directory]::CreateDirectory((Join-Path (Get-Location) $Destination)) | Out-Null
for ($i = 0; $i -lt $groups.Count; $i++) {
  $art = $groups[$i].SelectSingleNode('./*[local-name()="g"]')
  if (!$art) { throw "Missing illustration $i" }
  $doc = New-Object System.Xml.XmlDocument
  $root = $doc.CreateElement("svg", $ns)
  $center = $centers[$i].Split(",")
  $left = ([double]$center[0] - 42).ToString([Globalization.CultureInfo]::InvariantCulture)
  $top = ([double]$center[1] - 42).ToString([Globalization.CultureInfo]::InvariantCulture)
  $root.SetAttribute("viewBox", "$left $top 84 84")
  $root.SetAttribute("width", "84")
  $root.SetAttribute("height", "84")
  $doc.AppendChild($root) | Out-Null
  $defs = $doc.CreateElement("defs", $ns)
  $root.AppendChild($defs) | Out-Null
  $refs = @([regex]::Matches($art.OuterXml, 'url\(#([^)]*)\)') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
  foreach ($id in $refs) {
    $definition = $sheet.SelectSingleNode("//*[local-name()='defs']/*[@id='$id']")
    if (!$definition) { throw "Missing definition $id" }
    $copy = $doc.ImportNode($definition, $true)
    # SVG presentation attributes also work with Flutter's vector parser.
    foreach ($stop in @($copy.SelectNodes('.//*[local-name()="stop"]'))) {
      if ($stop.HasAttribute("style")) {
        foreach ($pair in $stop.GetAttribute("style").Split(";")) {
          $parts = $pair.Split(":", 2)
          if ($parts.Count -eq 2) { $stop.SetAttribute($parts[0].Trim(), $parts[1].Trim()) }
        }
        $stop.RemoveAttribute("style")
      }
    }
    $defs.AppendChild($copy) | Out-Null
  }
  if ($refs.Count -eq 0) { $root.RemoveChild($defs) | Out-Null }
  $copy = $doc.ImportNode($art, $true)
  $copy.RemoveAttribute("transform")
  # flutter_svg does not render SVG text. Outline the package's FOOD mark
  # using the local sans-serif face, keeping its original anchor and baseline.
  foreach ($text in @($copy.SelectNodes('.//*[local-name()="text"]'))) {
    $culture = [Globalization.CultureInfo]::InvariantCulture
    $font = New-Object System.Windows.Media.Typeface("Arial")
    $formatted = New-Object System.Windows.Media.FormattedText($text.InnerText, $culture, [System.Windows.FlowDirection]::LeftToRight, $font, [double]$text.GetAttribute("font-size"), [System.Windows.Media.Brushes]::Black, 1)
    $x = [double]$text.GetAttribute("x") - $formatted.Width / 2
    $y = [double]$text.GetAttribute("y") - $formatted.Baseline
    $geometry = $formatted.BuildGeometry((New-Object System.Windows.Point($x, $y)))
    $pathGeometry = [System.Windows.Media.PathGeometry]::CreateFromGeometry($geometry)
    $outline = $pathGeometry.ToString($culture) -replace '^F[01]', ''
    $path = $doc.CreateElement("path", $ns)
    $path.SetAttribute("d", $outline)
    $path.SetAttribute("fill", $text.GetAttribute("fill"))
    $path.SetAttribute("fill-rule", "nonzero")
    $text.ParentNode.ReplaceChild($path, $text) | Out-Null
  }
  $root.AppendChild($copy) | Out-Null
  $path = Join-Path $Destination ($names[$i] + ".svg")
  [IO.File]::WriteAllText((Join-Path (Get-Location) $path), $doc.OuterXml + "`n", (New-Object Text.UTF8Encoding($false)))
}
