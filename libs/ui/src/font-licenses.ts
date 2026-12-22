/// <reference path="./text-files.d.ts" />
import archivo from "../../../assets/fonts/OFL-archivo.txt";
import atkinson from "../../../assets/fonts/OFL-atkinsonhyperlegible.txt";
import overpass from "../../../assets/fonts/OFL-overpass.txt";
import playpen from "../../../assets/fonts/OFL-playpensans.txt";

/** Lizenztexte der mitgelieferten Schriften; werden erst beim Öffnen geladen. */
export const fontLicenses = [
  `Overpass\n\n${overpass}`,
  `Playpen Sans\n\n${playpen}`,
  `Atkinson Hyperlegible\n\n${atkinson}`,
  `Archivo\n\n${archivo}`,
];
