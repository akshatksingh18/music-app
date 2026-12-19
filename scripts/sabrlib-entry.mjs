// Entry for Web/sabrlib.js: the parts of googlevideo (LuanRT, MIT) the SABR fetch uses, as one
// script. Rebuild (outside the repository): npm install googlevideo@5.2.0 esbuild --ignore-scripts,
// then npx esbuild sabrlib-entry.mjs --bundle --minify --format=iife --target=safari17
// --legal-comments=none --outfile=sabrlib.body.js, and put the header of Web/sabrlib.js on top.
import { SabrStream } from 'googlevideo/sabr-stream';
import { UmpWriter, CompositeBuffer } from 'googlevideo/ump';
import { EnabledTrackTypes, buildSabrFormat, Logger, LogLevel } from 'googlevideo/utils';
import { VideoPlaybackAbrRequest, MediaHeader, FormatInitializationMetadata, UMPPartId } from 'googlevideo/protos';
Logger.getInstance().setLogLevels(LogLevel.NONE);
globalThis.MusicAppSabrLib = {
  SabrStream, EnabledTrackTypes, buildSabrFormat, VideoPlaybackAbrRequest,
  // For the Node tests' fake stream only.
  UmpWriter, CompositeBuffer, MediaHeader, FormatInitializationMetadata, UMPPartId,
};
