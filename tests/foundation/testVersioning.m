% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function tests = testVersioning
%TESTVERSIONING Verify independent generations, schema validation, and safe persistence.
tests = functiontests(localfunctions);
end
function setupOnce(t)
root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
t.applyFixture(matlab.unittest.fixtures.PathFixture(root));
oops.setup.setupSearchPath(); oops.setup.matlabx(BioFormats=false); logger = oops.Log.get(); logger.PrintToCommandWindow = false;
end
function setup(t)
folder = tempname; mkdir(folder); t.TestData.Folder = folder;
end
function teardown(t)
rmdir(t.TestData.Folder,'s');
end
function teardownOnce(~)
oops.Log.close();
end
function testNumericVersionOrdering(t)
t.verifyEqual(oops.Version.compare("2.0","2.0.0"),0);
t.verifyEqual(oops.Version.compare("2","2.0.0"),0);
t.verifyEqual(oops.Version.compare("1.100.0","2.0.0"),-1);
t.verifyEqual(oops.Version.compare("2.0.100","2.1.0"),-1);
t.verifyEqual(oops.Version.compare("2.10.0","2.9.999"),1);
t.verifyEqual(oops.Version.compare("2.0.1","2.0.0"),1);
for value = ["","unknown","2.0.0.1","2.-1","2.0-beta"]
    t.verifyError(@() oops.Version.compare(value,"2.0.0"),'oops:version:InvalidVersion');
end
end
function testAllMetadataUsesInfo(t)
s = oops.config.Settings(); cleaner = onCleanup(@() delete(s)); S = s.toStruct();
t.verifyEqual(string(S.Version),oops.Info.Version);
t.verifyEqual(string(S.SettingsSchemaVersion),oops.Info.SettingsSchemaVersion);
t.verifyEqual(string(S.FactoryDefaultsVersion),oops.Info.FactoryDefaultsVersion);
t.verifyNotEmpty(regexp(oops.Info.Version,'^\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?$','once'));
p = oops.model.Project(); projectCleaner = onCleanup(@() delete(p));
t.verifyEqual(p.Version,oops.Info.Version); t.verifyEqual(p.SchemaVersion,oops.Info.ProjectSchemaVersion);
end
function testRecognizedFieldsAndConstructorDefaults(t)
s = oops.config.Settings(); cleaner = onCleanup(@() delete(s));
S = struct('SettingsSchemaVersion',oops.Info.SettingsSchemaVersion, ...
    'Segmentation',struct('MinimumArea',42,'RetiredSetting',true), ...
    'Display',struct('RetiredToggle',true), ...
    'Theme',struct('ThemeID',"midnight"),'RetiredDomain',struct('Value',1));
s.fromStruct(S);
t.verifyEqual(s.Segmentation.MinimumArea,42);
t.verifyEqual(s.Display.KeepAutoDisplayIntensity,false);
t.verifyEqual(s.Theme.ThemeID,"midnight");
t.verifyEqual(s.Theme.Overrides,struct());
end
function testLoadDoesNotRewriteSettings(t)
file = fullfile(t.TestData.Folder,'settings.json');
S = struct('SettingsSchemaVersion',oops.Info.SettingsSchemaVersion, ...
    'FactoryDefaultsVersion',"0.3.0",'Segmentation',struct('MinimumArea',42));
original = jsonencode(S);
write(file,original);
s = oops.config.Settings.load(file); cleaner = onCleanup(@() delete(s));
t.verifyEqual(s.Segmentation.MinimumArea,42);
t.verifyEqual(fileread(file),original);
t.verifyEmpty(dir(fullfile(t.TestData.Folder,'*.bak')));
s.Segmentation.MinimumArea = 77;
s.save(file);
again = oops.config.Settings.load(file); otherCleaner = onCleanup(@() delete(again));
t.verifyEqual(again.toStruct(),s.toStruct());
end
function testMissingAndOlderSchemasAreRejected(t)
s = oops.config.Settings(); cleaner = onCleanup(@() delete(s));
t.verifyError(@() s.fromStruct(struct()),'oops:config:IncompatibleSchema');
S = s.toStruct();
S.SettingsSchemaVersion = "1.9.0";
t.verifyError(@() s.fromStruct(S),'oops:config:IncompatibleSchema');
end
function testFutureSchemaCannotRewriteAFile(t)
s = oops.config.Settings(); cleaner = onCleanup(@() delete(s)); S = s.toStruct();
S.SettingsSchemaVersion = '9.0.0'; file = fullfile(t.TestData.Folder,'future.json');
original = jsonencode(S); write(file,original);
t.verifyError(@() oops.config.Settings.load(file),'oops:config:IncompatibleSchema');
t.verifyEqual(fileread(file),original);
end
function testFutureFactoryDefaultsCannotRewriteAppSettings(t)
s = oops.config.Settings(); cleaner = onCleanup(@() delete(s)); S = s.toStruct();
S.FactoryDefaultsVersion = '9.0.0'; file = fullfile(t.TestData.Folder,'future-defaults.json');
original = jsonencode(S); write(file,original);
t.verifyError(@() oops.config.Settings.load(file),'oops:config:NewerFactoryDefaults');
t.verifyEqual(fileread(file),original);
% Embedded snapshots keep their explicit values regardless of factory generation.
s.fromStruct(S); t.verifyEqual(s.Segmentation.MinimumArea,S.Segmentation.MinimumArea);
end
function write(file,contents)
fid = fopen(file,'w','n','UTF-8'); cleaner = onCleanup(@() fclose(fid)); fprintf(fid,'%s',contents);
end
