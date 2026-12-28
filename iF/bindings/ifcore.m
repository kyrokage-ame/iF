% Subset binding (MATLAB); full ABI in ifcore.h.
% libifcore and ifcore.h must be on the MATLAB path.
if ~libisloaded('libifcore')
    loadlibrary('libifcore', 'ifcore.h');
end
disp(calllib('libifcore', 'illca_version'));
