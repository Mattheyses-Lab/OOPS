function mustBeOptionalRGB(value)
%MUSTBEOPTIONALRGB Require an empty override or a finite RGB row vector.
    if ~isempty(value)
        validateattributes(value,{'double'},{'size',[1 3],'real','finite','>=',0,'<=',1});
    end
end
